// world4 Kernel — the world kernel's 64 fixed steps on the engine's task
// pool with 4 threads.
//
// Mirrors c/world4.c: pair finding, island linking and contact colouring stay
// sequential (they share the union-find and contact colours); the eight-colour
// solver, per-body integration/gravity and the sleep pass run as parallel
// chunks whose writes are disjoint. The checksum folds the same values as
// world, so world4 must equal world bit-for-bit.
//
// State is structure-of-arrays over flat lists: awake/inv-mass per body,
// position/velocity 3N, contacts as (a, b, normal 3C). The chunk callbacks
// read the global SoA state, so their hot loops are plain element arithmetic.
import xlib.hash
import xlib.bench
import std.array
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

class WorldState {
    public let mutable awake: [integer]
    public let mutable inv_mass: [float]
    public let mutable pos: [float]
    public let mutable vel: [float]
    public let mutable contact_a: [integer]
    public let mutable contact_b: [integer]
    public let mutable contact_n: [float]
    public let mutable parent: [integer]
    public let mutable colour: [integer]
    public let mutable body_colour: [integer]
    public let mutable pool: *()
    public let mutable ncontacts: integer
    public let mutable current_colour: integer
    public new() {
        this.awake = [] as [integer]
        this.inv_mass = [] as [float]
        this.pos = [] as [float]
        this.vel = [] as [float]
        this.contact_a = [] as [integer]
        this.contact_b = [] as [integer]
        this.contact_n = [] as [float]
        this.parent = [] as [integer]
        this.colour = [] as [integer]
        this.body_colour = [] as [integer]
        this.pool = x_task_pool_create(THREADS)
        this.ncontacts = 0
        this.current_colour = 0
    }
}

function find(parent: [integer], x0: integer) -> integer {
    let mut x = x0
    while true {
        let mut px = 0
        unsafe { px = x_list_get_int_unchecked(parent, x) }
        if px == x {
            return x
        }
        let mut ppx = 0
        unsafe {
            ppx = x_list_get_int_unchecked(parent, px)
            x_list_set_int_unchecked(parent, x, ppx)
        }
        x = ppx
    }
    x
}

// The active world. The global instance is the state itself (the pool is
// created with it), shared with the task callbacks.
let mut world = WorldState()

// Solve one colour's slice of the contact list. Colours touch disjoint body
// sets, so parallel chunks never write the same body.
function solve_colour_chunk(begin: integer, end: integer, data: *()) -> unit {
    let w = world
    let col = w.current_colour
    let awake = w.awake
    let inv_mass = w.inv_mass
    let vel = w.vel
    let contact_a = w.contact_a
    let contact_b = w.contact_b
    let contact_n = w.contact_n
    let colour = w.colour
    let mut c = begin
    while c < end {
        let mut cc = 0
        unsafe { cc = x_list_get_int_unchecked(colour, c) }
        if cc == col {
            let mut a = 0
            let mut b = 0
            let mut aw_a = 0
            let mut aw_b = 0
            unsafe {
                a = x_list_get_int_unchecked(contact_a, c)
                b = x_list_get_int_unchecked(contact_b, c)
                aw_a = x_list_get_int_unchecked(awake, a)
                aw_b = x_list_get_int_unchecked(awake, b)
            }
            if aw_a == 1 or aw_b == 1 {
                let mut nx = 0.0
                let mut ny = 0.0
                let mut nz = 0.0
                let mut vax = 0.0
                let mut vay = 0.0
                let mut vaz = 0.0
                let mut vbx = 0.0
                let mut vby = 0.0
                let mut vbz = 0.0
                unsafe {
                    nx = x_list_get_double_unchecked(contact_n, c * 3)
                    ny = x_list_get_double_unchecked(contact_n, c * 3 + 1)
                    nz = x_list_get_double_unchecked(contact_n, c * 3 + 2)
                    vax = x_list_get_double_unchecked(vel, a * 3)
                    vay = x_list_get_double_unchecked(vel, a * 3 + 1)
                    vaz = x_list_get_double_unchecked(vel, a * 3 + 2)
                    vbx = x_list_get_double_unchecked(vel, b * 3)
                    vby = x_list_get_double_unchecked(vel, b * 3 + 1)
                    vbz = x_list_get_double_unchecked(vel, b * 3 + 2)
                }
                let relx = vbx - vax
                let rely = vby - vay
                let relz = vbz - vaz
                let vn = relx * nx + rely * ny + relz * nz
                if vn < 0.0 {
                    let mut ma = 0.0
                    let mut mb = 0.0
                    unsafe {
                        ma = x_list_get_double_unchecked(inv_mass, a)
                        mb = x_list_get_double_unchecked(inv_mass, b)
                    }
                    let j = 0.0 - vn / (ma + mb)
                    let impx = nx * j
                    let impy = ny * j
                    let impz = nz * j
                    unsafe {
                        x_list_set_double_unchecked(vel, a * 3, vax - impx * ma)
                        x_list_set_double_unchecked(vel, a * 3 + 1, vay - impy * ma)
                        x_list_set_double_unchecked(vel, a * 3 + 2, vaz - impz * ma)
                        x_list_set_double_unchecked(vel, b * 3, vbx + impx * mb)
                        x_list_set_double_unchecked(vel, b * 3 + 1, vby + impy * mb)
                        x_list_set_double_unchecked(vel, b * 3 + 2, vbz + impz * mb)
                    }
                }
            }
        }
        c = c + 1
    }
}

function integrate_chunk(begin: integer, end: integer, data: *()) -> unit {
    let w = world
    let awake = w.awake
    let pos = w.pos
    let vel = w.vel
    let mut i = begin
    while i < end {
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
}

function sleep_chunk(begin: integer, end: integer, data: *()) -> unit {
    let w = world
    let vel = w.vel
    let mut i = begin
    while i < end {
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
        // Pair finding (sequential: the contact list is shared).
        let mut ncontacts = 0
        let mut p = 0
        while p < PILES {
            let mut k = 0
            while k < PILE_BODIES - 1 {
                let a = p * PILE_BODIES + k
                let b = a + 1
                if ncontacts < MAX_CONTACTS {
                    unsafe {
                        x_list_set_int_unchecked(contact_a, ncontacts, a)
                        x_list_set_int_unchecked(contact_b, ncontacts, b)
                        x_list_set_double_unchecked(contact_n, ncontacts * 3, 0.0)
                        x_list_set_double_unchecked(contact_n, ncontacts * 3 + 1, 1.0)
                        x_list_set_double_unchecked(contact_n, ncontacts * 3 + 2, 0.0)
                    }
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
            let mut a = 0
            let mut b = 0
            let mut ca = 0
            let mut cb = 0
            unsafe {
                a = x_list_get_int_unchecked(contact_a, c)
                b = x_list_get_int_unchecked(contact_b, c)
                ca = x_list_get_int_unchecked(body_colour, a)
                cb = x_list_get_int_unchecked(body_colour, b)
            }
            let mut used = 0
            if ca >= 0 {
                used = used | (1 << ca)
            }
            if cb >= 0 {
                used = used | (1 << cb)
            }
            let mut col = 0
            while (used & (1 << col)) != 0 {
                col = col + 1
            }
            unsafe {
                x_list_set_int_unchecked(body_colour, a, col)
                x_list_set_int_unchecked(body_colour, b, col)
                x_list_set_int_unchecked(colour, c, col)
            }
            c = c + 1
        }
        // Parallel colour solve: one colour at a time, each split across the
        // pool. Colours touch disjoint body sets, so chunks never collide.
        let mut col = 0
        while col < 8 {
            state.current_colour = col
            x_task_pool_parallel_for(state.pool, ncontacts, 64, solve_colour_chunk, state.pool)
            col = col + 1
        }
        x_task_pool_parallel_for(state.pool, BODIES, 512, integrate_chunk, state.pool)
        x_task_pool_parallel_for(state.pool, BODIES, 512, sleep_chunk, state.pool)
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
    let state = world
    let mut i = 0
    while i < BODIES {
        state.awake.push(1)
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
    report("world4", min_time(times), median_time(times), check)
    x_task_pool_destroy(state.pool)
    0
}
