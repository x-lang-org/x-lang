// world Kernel — 64 steps of the engine's whole fixed step for boxes.
//
// Mirrors c/world.c: piles of six boxes, a shove at step 45, pair finding,
// union-find islands, contact colouring, a colour-ordered sequential solver,
// integration with gravity and a sleep pass. Folds awake/contact counts and
// sampled poses by float bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const PILES = 144
const PILE_BODIES = 6
const BODIES = PILES * PILE_BODIES
const MAX_CONTACTS = BODIES * 8
const STEPS = 64
const SHOVE_STEP = 45

class Body {
    public let mutable awake: integer
    public let mutable pile: integer
    public let mutable inv_mass: float
    public new() {
        this.awake = 1
        this.pile = 0
        this.inv_mass = 1.0
    }
}

class BodyKin {
    public let mutable vel: Vec3
    public let mutable pos: Vec3
    public new() {
        this.vel = Vec3(0.0, 0.0, 0.0)
        this.pos = Vec3(0.0, 0.0, 0.0)
    }
}

class Contact {
    public let mutable a: integer
    public let mutable b: integer
    public let mutable normal: Vec3
    public new() {
        this.a = 0
        this.b = 0
        this.normal = Vec3(0.0, 1.0, 0.0)
    }
}

class WorldState {
    public let mutable bodies: [Body]
    public let mutable kin: [BodyKin]
    public let mutable contacts: [Contact]
    public let mutable parent: [integer]
    public let mutable colour: [integer]
    public let mutable body_colour: [integer]
    public new() {
        this.bodies = [] as [Body]
        this.kin = [] as [BodyKin]
        this.contacts = [] as [Contact]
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
    let bodies = state.bodies
    let kin = state.kin
    let mut p = 0
    while p < PILES {
        let gx = p % 12
        let gy = p / 12
        let mut k = 0
        while k < PILE_BODIES {
            let b = p * PILE_BODIES + k
            bodies[b].awake = 1
            kin[b].pos = Vec3((gx as float) * 3.0, (k as float) * 1.05, (gy as float) * 3.0)
            kin[b].vel = Vec3(0.0, 0.0, 0.0)
            k = k + 1
        }
        p = p + 1
    }
}

function run(state: WorldState) -> integer {
    let bodies = state.bodies
    let kin = state.kin
    let contacts = state.contacts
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
                    bodies[b].awake = 1
                    kin[b].vel = vec3_add(kin[b].vel, Vec3(0.5, 0.0, 0.2))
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
                    contacts[ncontacts].a = a
                    contacts[ncontacts].b = b
                    contacts[ncontacts].normal = Vec3(0.0, 1.0, 0.0)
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
            let ra = find(parent, contacts[c].a)
            let rb = find(parent, contacts[c].b)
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
            let a = contacts[c].a
            let b = contacts[c].b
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
                    let a = contacts[c].a
                    let b = contacts[c].b
                    if bodies[a].awake == 1 or bodies[b].awake == 1 {
                        let rel = vec3_sub(kin[b].vel, kin[a].vel)
                        let vn = vec3_dot(rel, contacts[c].normal)
                        if vn < 0.0 {
                            let j = 0.0 - vn / (bodies[a].inv_mass + bodies[b].inv_mass)
                            let imp = vec3_scale(contacts[c].normal, j)
                            kin[a].vel = vec3_sub(kin[a].vel, vec3_scale(imp, bodies[a].inv_mass))
                            kin[b].vel = vec3_add(kin[b].vel, vec3_scale(imp, bodies[b].inv_mass))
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
            if bodies[i].awake == 1 {
                kin[i].vel = vec3_add(kin[i].vel, Vec3(0.0, 0.0 - 0.05, 0.0))
                kin[i].pos = vec3_add(kin[i].pos, kin[i].vel)
            }
            i = i + 1
        }
        // Sleep pass: barely-moving bodies stop.
        i = 0
        while i < BODIES {
            let speed2 = vec3_dot(kin[i].vel, kin[i].vel)
            if speed2 < 0.0001 {
                kin[i].vel = Vec3(0.0, 0.0, 0.0)
            }
            i = i + 1
        }
        let mut awake = 0
        i = 0
        while i < BODIES {
            if bodies[i].awake == 1 {
                awake = awake + 1
            }
            i = i + 1
        }
        h = hash_add(h, (awake << 32) | ncontacts)
        let sy = kin[(step * 512) % BODIES].pos.y
        let vx = kin[(step * 512) % BODIES].vel.x
        h = hash_add(h, float_bits64(sy))
        h = hash_add(h, float_bits64(vx))
        step = step + 1
    }
    h
}

function main() -> integer {
    let state = WorldState()
    let mut i = 0
    while i < BODIES {
        let b = Body()
        b.pile = i / PILE_BODIES
        state.bodies.push(b)
        state.kin.push(BodyKin())
        state.parent.push(0)
        state.body_colour.push(0)
        i = i + 1
    }
    i = 0
    while i < MAX_CONTACTS {
        state.contacts.push(Contact())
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
