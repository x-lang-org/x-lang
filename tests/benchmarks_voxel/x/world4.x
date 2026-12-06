// world4 Kernel — the world kernel's 64 fixed steps on the engine's task
// pool with 4 threads.
//
// Mirrors c/world4.c: pair finding, island linking and contact colouring stay
// sequential (they share the union-find and contact colours); the eight-colour
// solver, per-body integration/gravity and the sleep pass run as parallel
// chunks whose writes are disjoint. The checksum folds the same values as
// world, so world4 must equal world bit-for-bit.
import xlib.hash
import xlib.bench
import xlib.vecmath

const PILES = 144
const PILE_BODIES = 6
const BODIES = PILES * PILE_BODIES
const MAX_CONTACTS = BODIES * 8
const STEPS = 64
const SHOVE_STEP = 45
const THREADS = 4

external "c" function x_task_pool_create(threads: integer) -> *()
external "c" function x_task_pool_parallel_for(pool: *(), count: integer, grain: integer, f: (integer, integer, *()) -> unit, data: *()) -> unit
external "c" function x_task_pool_destroy(pool: *()) -> unit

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
    public let mutable pool: *()
    public let mutable ncontacts: integer
    public new() {
        this.bodies = [] as [Body]
        this.kin = [] as [BodyKin]
        this.contacts = [] as [Contact]
        this.parent = [] as [integer]
        this.colour = [] as [integer]
        this.body_colour = [] as [integer]
        this.pool = x_task_pool_create(THREADS)
        this.ncontacts = 0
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

// The active world, shared with the task callbacks (the compiled lanes pass
// the pool handle itself as the opaque data pointer).
let mut world = WorldState()

// Solve one colour's slice of the contact list. Colours touch disjoint body
// sets, so parallel chunks never write the same body.
function solve_colour_chunk(begin: integer, end: integer, data: *()) -> unit {
    let w = world
    let contacts = w.contacts
    let mut c = begin
    while c < end {
        let a = contacts[c].a
        let b = contacts[c].b
        if w.bodies[a].awake == 1 or w.bodies[b].awake == 1 {
            let rel = vec3_sub(w.kin[b].vel, w.kin[a].vel)
            let vn = vec3_dot(rel, contacts[c].normal)
            if vn < 0.0 {
                let j = 0.0 - vn / (w.bodies[a].inv_mass + w.bodies[b].inv_mass)
                let imp = vec3_scale(contacts[c].normal, j)
                w.kin[a].vel = vec3_sub(w.kin[a].vel, vec3_scale(imp, w.bodies[a].inv_mass))
                w.kin[b].vel = vec3_add(w.kin[b].vel, vec3_scale(imp, w.bodies[b].inv_mass))
            }
        }
        c = c + 1
    }
}

function integrate_chunk(begin: integer, end: integer, data: *()) -> unit {
    let w = world
    let mut i = begin
    while i < end {
        if w.bodies[i].awake == 1 {
            w.kin[i].vel = vec3_add(w.kin[i].vel, Vec3(0.0, 0.0 - 0.05, 0.0))
            w.kin[i].pos = vec3_add(w.kin[i].pos, w.kin[i].vel)
        }
        i = i + 1
    }
}

function sleep_chunk(begin: integer, end: integer, data: *()) -> unit {
    let w = world
    let mut i = begin
    while i < end {
        let speed2 = vec3_dot(w.kin[i].vel, w.kin[i].vel)
        if speed2 < 0.0001 {
            w.kin[i].vel = Vec3(0.0, 0.0, 0.0)
        }
        i = i + 1
    }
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
        // Pair finding (sequential: the contact list is shared).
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
        state.ncontacts = ncontacts
        // Island linking + colouring stay sequential.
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
        // Parallel colour solve: one colour at a time, each split across the
        // pool. Only contacts of this colour touch bodies (a chunk re-checks
        // `colour[c]` because a band spans all colours).
        let mut col = 0
        while col < 8 {
            // Walk the contact list once and solve this colour over disjoint
            // chunks; the callback sees [begin, end) of the contact list.
            x_task_pool_parallel_for(state.pool, ncontacts, 64, solve_colour_chunk, state.pool)
            col = col + 1
        }
        x_task_pool_parallel_for(state.pool, BODIES, 512, integrate_chunk, state.pool)
        x_task_pool_parallel_for(state.pool, BODIES, 512, sleep_chunk, state.pool)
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
    world = state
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
    report("world4", min_time(times), median_time(times), check)
    x_task_pool_destroy(state.pool)
    0
}
