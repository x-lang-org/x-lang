// integrate Kernel — 32 steps of position, velocity and quaternion
// integration over 65536 bodies.
//
// Mirrors c/integrate.c: gravity adds to velocity, position advances by
// velocity, the quaternion is advanced by an angular velocity and renormalised
// each step. The full initial state is restored per repetition.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 65536
const STEPS = 32

class IntegrateState {
    public let mutable pos: [Vec3]
    public let mutable vel: [Vec3]
    public let mutable rot: [Quat]
    public let mutable angvel: [Vec3]
    public new() {
        this.pos = [] as [Vec3]
        this.vel = [] as [Vec3]
        this.rot = [] as [Quat]
        this.angvel = [] as [Vec3]
    }
}

function run(state: IntegrateState) -> integer {
    let pos = state.pos
    let vel = state.vel
    let rot = state.rot
    let angvel = state.angvel
    // Restore the full initial state so repetitions are identical.
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0x1d7)
        pos[i] = Vec3((hv & 255) as float - 128.0,
                      ((hv >> 8) & 255) as float - 128.0,
                      ((hv >> 16) & 255) as float - 128.0)
        vel[i] = Vec3(((hv >> 24) & 15) as float * 0.125,
                      ((hv >> 28) & 15) as float * 0.125,
                      ((hv >> 32) & 15) as float * 0.125)
        rot[i] = quat_norm(Quat(((hv >> 40) & 255) as float / 255.0 - 0.5,
                                ((hv >> 48) & 255) as float / 255.0 - 0.5,
                                ((hv >> 56) & 15) as float / 15.0 - 0.5,
                                0.5))
        i = i + 1
    }
    let mut h = 0
    let mut step = 0
    while step < STEPS {
        i = 0
        while i < BODIES {
            vel[i] = vec3_add(vel[i], Vec3(0.0, 0.0 - 9.8 * 0.01, 0.0))
            pos[i] = vec3_add(pos[i], vec3_scale(vel[i], 0.01))
            let dq = Quat(0.5 * angvel[i].x * 0.01, 0.5 * angvel[i].y * 0.01, 0.5 * angvel[i].z * 0.01, 1.0)
            rot[i] = quat_norm(quat_mul(dq, rot[i]))
            i = i + 1
        }
        let mut psum = 0.0
        i = 0
        while i < BODIES {
            // Group the three components first, then accumulate — the same
            // association order as the C reference.
            let one = pos[i].x + pos[i].y + pos[i].z
            psum = psum + one
            i = i + 1
        }
        h = hash_add(h, float_bits64(psum))
        let p = pos[step * 2048]
        h = hash_add(h, float_bits64(p.y))
        h = hash_add(h, float_bits64(rot[step * 2048].w))
        step = step + 1
    }
    h
}

function main() -> integer {
    let state = IntegrateState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0x1d7)
        state.pos.push(Vec3((hv & 255) as float - 128.0,
                            ((hv >> 8) & 255) as float - 128.0,
                            ((hv >> 16) & 255) as float - 128.0))
        state.vel.push(Vec3(((hv >> 24) & 15) as float * 0.125,
                            ((hv >> 28) & 15) as float * 0.125,
                            ((hv >> 32) & 15) as float * 0.125))
        state.rot.push(quat_norm(Quat(((hv >> 40) & 255) as float / 255.0 - 0.5,
                                      ((hv >> 48) & 255) as float / 255.0 - 0.5,
                                      ((hv >> 56) & 15) as float / 15.0 - 0.5,
                                      0.5)))
        state.angvel.push(Vec3(((hv >> 36) & 7) as float * 0.0625,
                               ((hv >> 44) & 7) as float * 0.0625,
                               ((hv >> 52) & 7) as float * 0.0625))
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
    report("integrate", min_time(times), median_time(times), check)
    0
}
