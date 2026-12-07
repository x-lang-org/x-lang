// world Kernel — 64 steps of the engine's whole fixed step for boxes.
//
// Mirrors c/world.c: piles of six boxes, a shove at step 45, pair finding,
// union-find islands, contact colouring, a colour-ordered sequential solver,
// integration with gravity and a sleep pass. Folds awake/contact counts and
// sampled poses by float bit pattern.
//
// State is structure-of-arrays over flat lists: awake/inv-mass per body,
// position/velocity 3N, contacts as (a, b, normal 3C).
import xlib.hash
import xlib.bench
import xlib.vecmath

const PILES = 144
const PILE_BODIES = 6
const BODIES = PILES * PILE_BODIES
const MAX_CONTACTS = BODIES * 8
const STEPS = 64
const SHOVE_STEP = 45

class WorldState {
    public let mutable awake: [integer]
    public let mutable pile: [integer]
    public let mutable inv_mass: [float]
    public let mutable pos: [float]
    public let mutable vel: [float]
    public let mutable contact_a: [integer]
    public let mutable contact_b: [integer]
    public let mutable contact_n: [float]
    public let mutable parent: [integer]
    public let mutable colour: [integer]
    public let mutable body_colour: [integer]
    public new() {
        this.awake = [] as [integer]
        this.pile = [] as [integer]
        this.inv_mass = [] as [float]
        this.pos = [] as [float]
        this.vel = [] as [float]
        this.contact_a = [] as [integer]
        this.contact_b = [] as [integer]
        this.contact_n = [] as [float]
        this.parent = [] as [integer]
        this.colour = [] as [integer]
        this.body_colour = [] as [integer]
    }
}

function find(parent: [integer], x0: integer) -> integer {
    let mut x = x0
    while parent[x] != x {
        parent[x] = parent[parent[x]]
        x = parent[x]
    }
    x
}

function restore(state: WorldState) -> unit {
    let awake = state.awake
    let pos = state.pos
    let vel = state.vel
    let mut p = 0
    while p < PILES {
        let gx = p % 12
        let gy = p / 12
        let mut k = 0
        while k < PILE_BODIES {
            let b = p * PILE_BODIES + k
            awake[b] = 1
            pos[b * 3] = (gx as float) * 3.0
            pos[b * 3 + 1] = (k as float) * 1.05
            pos[b * 3 + 2] = (gy as float) * 3.0
            vel[b * 3] = 0.0
            vel[b * 3 + 1] = 0.0
            vel[b * 3 + 2] = 0.0
            k = k + 1
        }
        p = p + 1
    }
}

function run(state: WorldState) -> integer {
    let awake = state.awake
    let inv_mass = state.inv_mass
    let pos = state.pos
    let vel = state.vel
    let contact_a = state.contact_a
    let contact_b = state.contact_b
    let contact_n = state.contact_n
    let parent = state.parent
    let colour = state.colour
    let body_colour = state.body_colour
    restore(state)
    let mut h = 0
    let mut step = 0
    while step < STEPS {
        if step == SHOVE_STEP {
            // Shove every eighth pile: wake it and give it lateral velocity.
            let mut p = 0
            while p < PILES {
                let mut k = 0
                while k < PILE_BODIES {
                    let b = p * PILE_BODIES + k
                    awake[b] = 1
                    vel[b * 3] = vel[b * 3] + 0.5
                    vel[b * 3 + 1] = vel[b * 3 + 1] + 0.0
                    vel[b * 3 + 2] = vel[b * 3 + 2] + 0.2
                    k = k + 1
                }
                p = p + 8
            }
        }
        // Pair finding: neighbouring boxes in a pile overlap.
        let mut ncontacts = 0
        let mut p = 0
        while p < PILES {
            let mut k = 0
            while k < PILE_BODIES - 1 {
                let a = p * PILE_BODIES + k
                let b = a + 1
                if ncontacts < MAX_CONTACTS {
                    contact_a[ncontacts] = a
                    contact_b[ncontacts] = b
                    contact_n[ncontacts * 3] = 0.0
                    contact_n[ncontacts * 3 + 1] = 1.0
                    contact_n[ncontacts * 3 + 2] = 0.0
                    ncontacts = ncontacts + 1
                }
                k = k + 1
            }
            p = p + 1
        }
        // Island linking (union-find), then contact colouring.
        let mut i = 0
        while i < BODIES {
            parent[i] = i
            i = i + 1
        }
        let mut c = 0
        while c < ncontacts {
            let ra = find(parent, contact_a[c])
            let rb = find(parent, contact_b[c])
            if ra != rb {
                if ra < rb {
                    parent[rb] = ra
                } else {
                    parent[ra] = rb
                }
            }
            c = c + 1
        }
        i = 0
        while i < BODIES {
            body_colour[i] = 0 - 1
            i = i + 1
        }
        c = 0
        while c < ncontacts {
            let a = contact_a[c]
            let b = contact_b[c]
            let mut used = 0
            if body_colour[a] >= 0 {
                used = used | (1 << body_colour[a])
            }
            if body_colour[b] >= 0 {
                used = used | (1 << body_colour[b])
            }
            let mut col = 0
            while (used & (1 << col)) != 0 {
                col = col + 1
            }
            body_colour[a] = col
            body_colour[b] = col
            colour[c] = col
            c = c + 1
        }
        // Colour-ordered sequential solver.
        let mut col = 0
        while col < 8 {
            c = 0
            while c < ncontacts {
                if colour[c] == col {
                    let a = contact_a[c]
                    let b = contact_b[c]
                    if awake[a] == 1 or awake[b] == 1 {
                        let nx = contact_n[c * 3]
                        let ny = contact_n[c * 3 + 1]
                        let nz = contact_n[c * 3 + 2]
                        let relx = vel[b * 3] - vel[a * 3]
                        let rely = vel[b * 3 + 1] - vel[a * 3 + 1]
                        let relz = vel[b * 3 + 2] - vel[a * 3 + 2]
                        let vn = relx * nx + rely * ny + relz * nz
                        if vn < 0.0 {
                            let j = 0.0 - vn / (inv_mass[a] + inv_mass[b])
                            let impx = nx * j
                            let impy = ny * j
                            let impz = nz * j
                            let ma = inv_mass[a]
                            let mb = inv_mass[b]
                            vel[a * 3] = vel[a * 3] - impx * ma
                            vel[a * 3 + 1] = vel[a * 3 + 1] - impy * ma
                            vel[a * 3 + 2] = vel[a * 3 + 2] - impz * ma
                            vel[b * 3] = vel[b * 3] + impx * mb
                            vel[b * 3 + 1] = vel[b * 3 + 1] + impy * mb
                            vel[b * 3 + 2] = vel[b * 3 + 2] + impz * mb
                        }
                    }
                }
                c = c + 1
            }
            col = col + 1
        }
        // Position integration and gravity.
        i = 0
        while i < BODIES {
            if awake[i] == 1 {
                vel[i * 3] = vel[i * 3] + 0.0
                vel[i * 3 + 1] = vel[i * 3 + 1] + (0.0 - 0.05)
                vel[i * 3 + 2] = vel[i * 3 + 2] + 0.0
                pos[i * 3] = pos[i * 3] + vel[i * 3]
                pos[i * 3 + 1] = pos[i * 3 + 1] + vel[i * 3 + 1]
                pos[i * 3 + 2] = pos[i * 3 + 2] + vel[i * 3 + 2]
            }
            i = i + 1
        }
        // Sleep pass: barely-moving bodies stop.
        i = 0
        while i < BODIES {
            let vx = vel[i * 3]
            let vy = vel[i * 3 + 1]
            let vz = vel[i * 3 + 2]
            let speed2 = vx * vx + vy * vy + vz * vz
            if speed2 < 0.0001 {
                vel[i * 3] = 0.0
                vel[i * 3 + 1] = 0.0
                vel[i * 3 + 2] = 0.0
            }
            i = i + 1
        }
        let mut awake_count = 0
        i = 0
        while i < BODIES {
            if awake[i] == 1 {
                awake_count = awake_count + 1
            }
            i = i + 1
        }
        h = hash_add(h, (awake_count << 32) | ncontacts)
        let sample = (step * 512) % BODIES
        h = hash_add(h, float_bits64(pos[sample * 3 + 1]))
        h = hash_add(h, float_bits64(vel[sample * 3]))
        step = step + 1
    }
    h
}

function main() -> integer {
    let state = WorldState()
    let mut i = 0
    while i < BODIES {
        state.awake.push(1)
        state.pile.push(i / PILE_BODIES)
        state.inv_mass.push(1.0)
        state.pos.push(0.0)
        state.pos.push(0.0)
        state.pos.push(0.0)
        state.vel.push(0.0)
        state.vel.push(0.0)
        state.vel.push(0.0)
        state.parent.push(0)
        state.body_colour.push(0)
        i = i + 1
    }
    i = 0
    while i < MAX_CONTACTS {
        state.contact_a.push(0)
        state.contact_b.push(0)
        state.contact_n.push(0.0)
        state.contact_n.push(1.0)
        state.contact_n.push(0.0)
        state.colour.push(0)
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
    report("world", min_time(times), median_time(times), check)
    0
}
