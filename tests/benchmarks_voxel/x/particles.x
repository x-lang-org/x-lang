// particles Kernel — the engine's particle emitter step: 12 emitters of 2048
// particles, 6 substeps, curve acceleration, floor collision and sub-emitter
// spawning.
//
// Mirrors c/particles.c: positions and velocities advance by the curve
// acceleration, the floor plane reflects with a damping factor and aged
// particles respawn a child slot; the checksum folds live counts and sampled
// positions/velocities by float bit pattern.
//
// State is structure-of-arrays over flat [float]/[integer] lists, so each
// particle step is plain element arithmetic and the sub-emitter child write
// is just another index.
import xlib.hash
import xlib.bench

const EMITTERS = 12
const PER_EMITTER = 2048
const PARTICLES = EMITTERS * PER_EMITTER
const SUBSTEPS = 6
const MAX_AGE = 120

class EmitterState {
    public let mutable pos: [float]
    public let mutable vel: [float]
    public let mutable age: [integer]
    public let mutable alive: [integer]
    public new() {
        this.pos = [] as [float]
        this.vel = [] as [float]
        this.age = [] as [integer]
        this.alive = [] as [integer]
    }
}

function restore(state: EmitterState) -> unit {
    let pos = state.pos
    let vel = state.vel
    let age = state.age
    let alive = state.alive
    let mut idx = 0
    while idx < PARTICLES {
        let hh = mix64(idx ^ 0x73a1)
        pos[idx * 3] = (hh & 255) as float * 0.5
        pos[idx * 3 + 1] = ((hh >> 8) & 255) as float * 0.5 + 4.0
        pos[idx * 3 + 2] = ((hh >> 16) & 255) as float * 0.5
        vel[idx * 3] = ((hh >> 24) & 63) as float * 0.05 - 1.5
        vel[idx * 3 + 1] = ((hh >> 30) & 63) as float * 0.1 + 0.5
        vel[idx * 3 + 2] = ((hh >> 36) & 63) as float * 0.05 - 1.5
        age[idx] = (hh & 63) as integer
        alive[idx] = 1
        idx = idx + 1
    }
}

function run(state: EmitterState) -> integer {
    let pos = state.pos
    let vel = state.vel
    let age = state.age
    let alive = state.alive
    restore(state)
    let mut h = 0
    let mut sub = 0
    while sub < SUBSTEPS {
        let mut em = 0
        while em < EMITTERS {
            let base = em * PER_EMITTER
            let mut i = 0
            while i < PER_EMITTER {
                let idx = base + i
                if alive[idx] == 1 {
                    let b3 = idx * 3
                    let a = age[idx]
                    let drag = 0.0 - 0.02 * ((a & 7) as float)
                    // vec3_add(vel, curve_accel(age))
                    let vx = vel[b3] + drag
                    let vy = vel[b3 + 1] + (0.0 - 0.15)
                    let vz = vel[b3 + 2] + drag
                    vel[b3] = vx
                    vel[b3 + 1] = vy
                    vel[b3 + 2] = vz
                    // vec3_add(pos, vel)
                    let mut px = pos[b3] + vx
                    let mut py = pos[b3 + 1] + vy
                    let mut pz = pos[b3 + 2] + vz
                    if py < 0.0 {
                        py = 0.0
                        vy = 0.0 - vy * 0.4
                        // p.pos = (px, 0, pz); p.vel = (vx, vy, vz)
                        vel[b3 + 1] = vy
                    }
                    pos[b3] = px
                    pos[b3 + 1] = py
                    pos[b3 + 2] = pz
                    let a2 = a + 1
                    age[idx] = a2
                    if a2 > MAX_AGE {
                        alive[idx] = 0
                        // Sub emitter: respawn another slot as a child.
                        let child = base + ((i * 7 + sub) % PER_EMITTER)
                        if alive[child] == 1 {
                            let c3 = child * 3
                            vel[c3] = vel[c3] + px * 0.01
                            vel[c3 + 1] = vel[c3 + 1] + (py + 0.5) * 0.01
                            vel[c3 + 2] = vel[c3 + 2] + pz * 0.01
                        }
                    }
                }
                i = i + 1
            }
            em = em + 1
        }
        // Fold the per-substep aggregate of each emitter.
        em = 0
        while em < EMITTERS {
            let base = em * PER_EMITTER
            let mut live = 0
            let mut i = 0
            while i < PER_EMITTER {
                if alive[base + i] == 1 {
                    live = live + 1
                }
                i = i + 1
            }
            h = hash_add(h, live)
            let s = base + ((sub * 341 + em) % PER_EMITTER)
            h = hash_add(h, float_bits64(pos[s * 3 + 1]))
            h = hash_add(h, float_bits64(vel[s * 3]))
            em = em + 1
        }
        sub = sub + 1
    }
    h
}

function main() -> integer {
    let state = EmitterState()
    let mut i = 0
    while i < PARTICLES {
        state.pos.push(0.0)
        state.pos.push(0.0)
        state.pos.push(0.0)
        state.vel.push(0.0)
        state.vel.push(0.0)
        state.vel.push(0.0)
        state.age.push(0)
        state.alive.push(1)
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
    report("particles", min_time(times), median_time(times), check)
    0
}
