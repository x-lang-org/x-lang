// solve Kernel — 8 frames of substepped sequential impulses, 4096 bodies,
// 16384 contacts.
//
// Mirrors c/solve.c: Gauss-Seidel impulse passes over contacts with combined
// inverse masses, implicit anchor integration, and per-frame velocity sums
// folded by float bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 4096
const CONTACTS = 16384
const FRAMES = 8
const SUBSTEPS = 4

class SolveState {
    public let mutable velocity: [Vec3]
    public let mutable mass: [float]
    public let mutable normal: [Vec3]
    public let mutable pair: [integer]
    public let mutable anchor: [Vec3]
    public new() {
        this.velocity = [] as [Vec3]
        this.mass = [] as [float]
        this.normal = [] as [Vec3]
        this.pair = [] as [integer]
        this.anchor = [] as [Vec3]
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
        velocity[i] = Vec3(0.0, 0.0, 0.0)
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
                let n = normal[c]
                let rel = vec3_sub(velocity[b], velocity[a])
                let vn = vec3_dot(rel, n)
                if vn < 0.0 {
                    let j = 0.0 - vn / (1.0 / mass[a] + 1.0 / mass[b])
                    let imp = vec3_scale(n, j)
                    velocity[a] = vec3_sub(velocity[a], vec3_scale(imp, 1.0 / mass[a]))
                    velocity[b] = vec3_add(velocity[b], vec3_scale(imp, 1.0 / mass[b]))
                }
                c = c + 1
            }
            i = 0
            while i < BODIES {
                anchor[i] = vec3_add(anchor[i], vec3_scale(velocity[i], 0.25 / SUBSTEPS))
                i = i + 1
            }
            sub = sub + 1
        }
        let mut vsum = 0.0
        i = 0
        while i < BODIES {
            vsum = vsum + vec3_dot(velocity[i], velocity[i])
            i = i + 1
        }
        h = hash_add(h, float_bits64(vsum))
        let v = velocity[frame % BODIES]
        h = hash_add(h, float_bits64(v.x))
        h = hash_add(h, float_bits64(anchor[frame % BODIES].y))
        frame = frame + 1
    }
    h
}

function main() -> integer {
    let state = SolveState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0x501e)
        state.velocity.push(Vec3(0.0, 0.0, 0.0))
        state.mass.push(1.0 + (hv & 15) as float * 0.125)
        state.anchor.push(Vec3((hv & 63) as float * 0.5,
                               ((hv >> 6) & 63) as float * 0.5,
                               ((hv >> 12) & 63) as float * 0.5))
        i = i + 1
    }
    let mut c = 0
    while c < CONTACTS {
        let hv = mix64(c ^ 0xc07)
        state.pair.push(hv & (BODIES - 1))
        state.pair.push((hv >> 12) & (BODIES - 1))
        state.normal.push(vec3_norm(Vec3(((hv >> 24) & 255) as float - 128.0,
                                         ((hv >> 32) & 255) as float - 128.0,
                                         ((hv >> 40) & 255) as float - 128.0)))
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
