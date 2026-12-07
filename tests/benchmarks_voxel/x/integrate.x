// integrate Kernel — 32 steps of position, velocity and quaternion
// integration over 65536 bodies.
//
// Mirrors c/integrate.c: gravity adds to velocity, position advances by
// velocity, the quaternion is advanced by an angular velocity and renormalised
// each step. The full initial state is restored per repetition.
//
// State is structure-of-arrays over flat [float] lists: every body's
// components live at pos[i*3..], rot[i*4..], so the hot loops are plain
// element arithmetic without per-body class objects.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 65536
const STEPS = 32

class IntegrateState {
    public let mutable pos: [float]
    public let mutable vel: [float]
    public let mutable rot: [float]
    public let mutable angvel: [float]
    public new() {
        this.pos = [] as [float]
        this.vel = [] as [float]
        this.rot = [] as [float]
        this.angvel = [] as [float]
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
        pos[i * 3] = (hv & 255) as float - 128.0
        pos[i * 3 + 1] = ((hv >> 8) & 255) as float - 128.0
        pos[i * 3 + 2] = ((hv >> 16) & 255) as float - 128.0
        vel[i * 3] = ((hv >> 24) & 15) as float * 0.125
        vel[i * 3 + 1] = ((hv >> 28) & 15) as float * 0.125
        vel[i * 3 + 2] = ((hv >> 32) & 15) as float * 0.125
        let qx = ((hv >> 40) & 255) as float / 255.0 - 0.5
        let qy = ((hv >> 48) & 255) as float / 255.0 - 0.5
        let qz = ((hv >> 56) & 15) as float / 15.0 - 0.5
        let qw = 0.5
        let l = sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
        if l < 1e-9 {
            rot[i * 4] = 0.0
            rot[i * 4 + 1] = 0.0
            rot[i * 4 + 2] = 0.0
            rot[i * 4 + 3] = 1.0
        } else {
            let inv = 1.0 / l
            rot[i * 4] = qx * inv
            rot[i * 4 + 1] = qy * inv
            rot[i * 4 + 2] = qz * inv
            rot[i * 4 + 3] = qw * inv
        }
        i = i + 1
    }
    let mut h = 0
    let mut step = 0
    while step < STEPS {
        i = 0
        while i < BODIES {
            let b3 = i * 3
            let vx = vel[b3] + 0.0
            let vy = vel[b3 + 1] + (0.0 - 9.8 * 0.01)
            let vz = vel[b3 + 2] + 0.0
            vel[b3] = vx
            vel[b3 + 1] = vy
            vel[b3 + 2] = vz
            pos[b3] = pos[b3] + vx * 0.01
            pos[b3 + 1] = pos[b3 + 1] + vy * 0.01
            pos[b3 + 2] = pos[b3 + 2] + vz * 0.01

            let b4 = i * 4
            let w = angvel[b3]
            let w2 = angvel[b3 + 1]
            let w3 = angvel[b3 + 2]
            let dx = 0.5 * w * 0.01
            let dy = 0.5 * w2 * 0.01
            let dz = 0.5 * w3 * 0.01
            let dw = 1.0
            let rx = rot[b4]
            let ry = rot[b4 + 1]
            let rz = rot[b4 + 2]
            let rw = rot[b4 + 3]
            // quat_mul(dq, rot), the same association order as the C reference.
            let nx = dw * rx + dx * rw + dy * rz - dz * ry
            let ny = dw * ry - dx * rz + dy * rw + dz * rx
            let nz = dw * rz + dx * ry - dy * rx + dz * rw
            let nw = dw * rw - dx * rx - dy * ry - dz * rz
            let l = sqrt(nx * nx + ny * ny + nz * nz + nw * nw)
            if l < 1e-9 {
                rot[b4] = 0.0
                rot[b4 + 1] = 0.0
                rot[b4 + 2] = 0.0
                rot[b4 + 3] = 1.0
            } else {
                let inv = 1.0 / l
                rot[b4] = nx * inv
                rot[b4 + 1] = ny * inv
                rot[b4 + 2] = nz * inv
                rot[b4 + 3] = nw * inv
            }
            i = i + 1
        }
        let mut psum = 0.0
        i = 0
        while i < BODIES {
            // Group the three components first, then accumulate — the same
            // association order as the C reference.
            let one = pos[i * 3] + pos[i * 3 + 1] + pos[i * 3 + 2]
            psum = psum + one
            i = i + 1
        }
        h = hash_add(h, float_bits64(psum))
        let sample = step * 2048
        h = hash_add(h, float_bits64(pos[sample * 3 + 1]))
        h = hash_add(h, float_bits64(rot[sample * 4 + 3]))
        step = step + 1
    }
    h
}

function main() -> integer {
    let state = IntegrateState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0x1d7)
        state.pos.push((hv & 255) as float - 128.0)
        state.pos.push(((hv >> 8) & 255) as float - 128.0)
        state.pos.push(((hv >> 16) & 255) as float - 128.0)
        state.vel.push(((hv >> 24) & 15) as float * 0.125)
        state.vel.push(((hv >> 28) & 15) as float * 0.125)
        state.vel.push(((hv >> 32) & 15) as float * 0.125)
        let qx = ((hv >> 40) & 255) as float / 255.0 - 0.5
        let qy = ((hv >> 48) & 255) as float / 255.0 - 0.5
        let qz = ((hv >> 56) & 15) as float / 15.0 - 0.5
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
        state.angvel.push(((hv >> 36) & 7) as float * 0.0625)
        state.angvel.push(((hv >> 44) & 7) as float * 0.0625)
        state.angvel.push(((hv >> 52) & 7) as float * 0.0625)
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
