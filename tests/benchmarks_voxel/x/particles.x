// particles Kernel — the engine's particle emitter step: 12 emitters of 2048
// particles, 6 substeps, curve acceleration, floor collision and sub-emitter
// spawning.
//
// Mirrors c/particles.c: positions and velocities advance by the curve
// acceleration, the floor plane reflects with a damping factor and aged
// particles respawn a child slot; the checksum folds live counts and sampled
// positions/velocities by float bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const EMITTERS = 12
const PER_EMITTER = 2048
const PARTICLES = EMITTERS * PER_EMITTER
const SUBSTEPS = 6
const MAX_AGE = 120

class Particle {
    public let mutable pos: Vec3
    public let mutable vel: Vec3
    public let mutable age: integer
    public let mutable alive: integer
    public new() {
        this.pos = Vec3(0.0, 0.0, 0.0)
        this.vel = Vec3(0.0, 0.0, 0.0)
        this.age = 0
        this.alive = 0
    }
}

class EmitterState {
    public let mutable parts: [Particle]
    public new() {
        this.parts = [] as [Particle]
    }
}

// The curve acceleration table, indexed by the particle's age bits.
function curve_accel(age: integer) -> Vec3 {
    let drag = 0.0 - 0.02 * ((age & 7) as float)
    Vec3(drag, 0.0 - 0.15, drag)
}

function restore(state: EmitterState) -> unit {
    let parts = state.parts
    let mut em = 0
    while em < EMITTERS {
        let mut i = 0
        while i < PER_EMITTER {
            let idx = em * PER_EMITTER + i
            let hh = mix64(idx ^ 0x73a1)
            parts[idx].pos = Vec3((hh & 255) as float * 0.5,
                                  ((hh >> 8) & 255) as float * 0.5 + 4.0,
                                  ((hh >> 16) & 255) as float * 0.5)
            parts[idx].vel = Vec3(((hh >> 24) & 63) as float * 0.05 - 1.5,
                                  ((hh >> 30) & 63) as float * 0.1 + 0.5,
                                  ((hh >> 36) & 63) as float * 0.05 - 1.5)
            parts[idx].age = (hh & 63) as integer
            parts[idx].alive = 1
            i = i + 1
        }
        em = em + 1
    }
}

function run(state: EmitterState) -> integer {
    let parts = state.parts
    restore(state)
    let mut h = 0
    let mut sub = 0
    while sub < SUBSTEPS {
        let mut em = 0
        while em < EMITTERS {
            let base = em * PER_EMITTER
            let mut i = 0
            while i < PER_EMITTER {
                let p = parts[base + i]
                if p.alive == 1 {
                    let a = curve_accel(p.age)
                    p.vel = vec3_add(p.vel, a)
                    p.pos = vec3_add(p.pos, p.vel)
                    if p.pos.y < 0.0 {
                        let y = 0.0
                        let vy = 0.0 - p.vel.y * 0.4
                        p.pos = Vec3(p.pos.x, y, p.pos.z)
                        p.vel = Vec3(p.vel.x, vy, p.vel.z)
                    }
                    p.age = p.age + 1
                    if p.age > MAX_AGE {
                        p.alive = 0
                        // Sub emitter: respawn another slot as a child.
                        let child = parts[base + ((i * 7 + sub) % PER_EMITTER)]
                        if child.alive == 1 {
                            let self = Vec3(p.pos.x, p.pos.y + 0.5, p.pos.z)
                            child.vel = vec3_add(child.vel, vec3_scale(self, 0.01))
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
                if parts[base + i].alive == 1 {
                    live = live + 1
                }
                i = i + 1
            }
            h = hash_add(h, live)
            let s = parts[base + ((sub * 341 + em) % PER_EMITTER)]
            h = hash_add(h, float_bits64(s.pos.y))
            h = hash_add(h, float_bits64(s.vel.x))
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
        let p = Particle()
        let em = i / PER_EMITTER
        let k = i % PER_EMITTER
        let hh = mix64((em * PER_EMITTER + k) ^ 0x73a1)
        p.pos = Vec3((hh & 255) as float * 0.5,
                     ((hh >> 8) & 255) as float * 0.5 + 4.0,
                     ((hh >> 16) & 255) as float * 0.5)
        p.vel = Vec3(((hh >> 24) & 63) as float * 0.05 - 1.5,
                     ((hh >> 30) & 63) as float * 0.1 + 0.5,
                     ((hh >> 36) & 63) as float * 0.05 - 1.5)
        p.age = (hh & 63) as integer
        p.alive = 1
        state.parts.push(p)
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
