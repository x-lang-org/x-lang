// solve Kernel — 8 frames of substepped sequential impulses, 4096 bodies,
// 16384 contacts.
//
// Mirrors c/solve.c: Gauss-Seidel impulse passes over contacts with combined
// inverse masses, implicit anchor integration, and per-frame velocity sums
// folded by float bit pattern.
//
// State is structure-of-arrays over flat [float]/[integer] lists, so the
// contact and anchor loops are plain element arithmetic.
import xlib.hash
import xlib.bench
import xlib.vecmath
import std.array

const BODIES = 4096
const CONTACTS = 16384
const FRAMES = 8
const SUBSTEPS = 4

class SolveState {
    public let mutable velocity: [float]
    public let mutable mass: [float]
    public let mutable normal: [float]
    public let mutable pair: [integer]
    public let mutable anchor: [float]
    public new() {
        this.velocity = [] as [float]
        this.mass = [] as [float]
        this.normal = [] as [float]
        this.pair = [] as [integer]
        this.anchor = [] as [float]
    }
}

function run(state: SolveState) -> integer {
    let velocity = state.velocity
    let mass = state.mass
    let normal = state.normal
    let pair = state.pair
    let anchor = state.anchor
    let mut i = 0
    while i < BODIES {
        velocity[i * 3] = 0.0
        velocity[i * 3 + 1] = 0.0
        velocity[i * 3 + 2] = 0.0
        i = i + 1
    }
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        let mut sub = 0
        while sub < SUBSTEPS {
            let mut c = 0
            while c < CONTACTS {
                let a = pair[c * 2]
                let b = pair[c * 2 + 1]
                let nx = normal[c * 3]
                let ny = normal[c * 3 + 1]
                let nz = normal[c * 3 + 2]
                // a and b are masked body ids, so every velocity/mass slot is
                // valid: explicit unchecked access removes the bounds tests.
                let mut va0 = 0.0
                let mut va1 = 0.0
                let mut va2 = 0.0
                let mut vb0 = 0.0
                let mut vb1 = 0.0
                let mut vb2 = 0.0
                let mut ma = 0.0
                let mut mb = 0.0
                unsafe {
                    va0 = x_list_get_double_unchecked(velocity, a * 3)
                    va1 = x_list_get_double_unchecked(velocity, a * 3 + 1)
                    va2 = x_list_get_double_unchecked(velocity, a * 3 + 2)
                    vb0 = x_list_get_double_unchecked(velocity, b * 3)
                    vb1 = x_list_get_double_unchecked(velocity, b * 3 + 1)
                    vb2 = x_list_get_double_unchecked(velocity, b * 3 + 2)
                    ma = 1.0 / x_list_get_double_unchecked(mass, a)
                    mb = 1.0 / x_list_get_double_unchecked(mass, b)
                }
                let relx = vb0 - va0
                let rely = vb1 - va1
                let relz = vb2 - va2
                let vn = relx * nx + rely * ny + relz * nz
                if vn < 0.0 {
                    let j = 0.0 - vn / (ma + mb)
                    let impx = nx * j
                    let impy = ny * j
                    let impz = nz * j
                    unsafe {
                        x_list_set_double_unchecked(velocity, a * 3, va0 - impx * ma)
                        x_list_set_double_unchecked(velocity, a * 3 + 1, va1 - impy * ma)
                        x_list_set_double_unchecked(velocity, a * 3 + 2, va2 - impz * ma)
                        x_list_set_double_unchecked(velocity, b * 3, vb0 + impx * mb)
                        x_list_set_double_unchecked(velocity, b * 3 + 1, vb1 + impy * mb)
                        x_list_set_double_unchecked(velocity, b * 3 + 2, vb2 + impz * mb)
                    }
                }
                c = c + 1
            }
            i = 0
            while i < BODIES {
                let step = 0.25 / SUBSTEPS
                anchor[i * 3] = anchor[i * 3] + velocity[i * 3] * step
                anchor[i * 3 + 1] = anchor[i * 3 + 1] + velocity[i * 3 + 1] * step
                anchor[i * 3 + 2] = anchor[i * 3 + 2] + velocity[i * 3 + 2] * step
                i = i + 1
            }
            sub = sub + 1
        }
        let mut vsum = 0.0
        i = 0
        while i < BODIES {
            let vx = velocity[i * 3]
            let vy = velocity[i * 3 + 1]
            let vz = velocity[i * 3 + 2]
            vsum = vsum + (vx * vx + vy * vy + vz * vz)
            i = i + 1
        }
        h = hash_add(h, float_bits64(vsum))
        let sampled = frame % BODIES
        h = hash_add(h, float_bits64(velocity[sampled * 3]))
        h = hash_add(h, float_bits64(anchor[sampled * 3 + 1]))
        frame = frame + 1
    }
    h
}

function main() -> integer {
    let state = SolveState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0x501e)
        state.velocity.push(0.0)
        state.velocity.push(0.0)
        state.velocity.push(0.0)
        state.mass.push(1.0 + (hv & 15) as float * 0.125)
        state.anchor.push((hv & 63) as float * 0.5)
        state.anchor.push(((hv >> 6) & 63) as float * 0.5)
        state.anchor.push(((hv >> 12) & 63) as float * 0.5)
        i = i + 1
    }
    let mut c = 0
    while c < CONTACTS {
        let hv = mix64(c ^ 0xc07)
        state.pair.push(hv & (BODIES - 1))
        state.pair.push((hv >> 12) & (BODIES - 1))
        // vec3_norm of (((hv >> 24) & 255) - 128, ((hv >> 32) & 255) - 128,
        //               ((hv >> 40) & 255) - 128)
        let nx = ((hv >> 24) & 255) as float - 128.0
        let ny = ((hv >> 32) & 255) as float - 128.0
        let nz = ((hv >> 40) & 255) as float - 128.0
        let l = sqrt(nx * nx + ny * ny + nz * nz)
        if l < 1e-9 {
            state.normal.push(0.0)
            state.normal.push(0.0)
            state.normal.push(0.0)
        } else {
            let inv = 1.0 / l
            state.normal.push(nx * inv)
            state.normal.push(ny * inv)
            state.normal.push(nz * inv)
        }
        c = c + 1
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
    report("solve", min_time(times), median_time(times), check)
    0
}
