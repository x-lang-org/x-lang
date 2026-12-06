// wide Kernel — 4 steps of the 8-lane contact solver: 8192 stacked bodies,
// 12k coloured contacts.
//
// Mirrors c/wide.c: contacts pack into eight-lane bundles, each bundle runs
// warm-start/bias/solve and a relaxed friction pass. Velocities and impulses
// fold by float bit pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 8192
const CONTACTS = 12288
const STEPS = 4
const LANES = 8

class WideState {
    public let mutable vel: [Vec3]
    public let mutable mass: [float]
    public let mutable normal: [Vec3]
    public let mutable impulse: [Vec3]
    public let mutable pair: [integer]
    public new() {
        this.vel = [] as [Vec3]
        this.mass = [] as [float]
        this.normal = [] as [Vec3]
        this.impulse = [] as [Vec3]
        this.pair = [] as [integer]
    }
}

function run(state: WideState) -> integer {
    let vel = state.vel
    let mass = state.mass
    let normal = state.normal
    let impulse = state.impulse
    let pair = state.pair
    // Restore the baseline velocities and clear the impulses each run.
    let mut i = 0
    while i < BODIES {
        let hb = mix64(i ^ 0x3ab1)
        vel[i] = Vec3((hb & 7) as float * 0.01, 0.0 - 0.5 - ((hb >> 3) & 7) as float * 0.05, 0.0)
        i = i + 1
    }
    i = 0
    while i < CONTACTS {
        impulse[i] = Vec3(0.0, 0.0, 0.0)
        i = i + 1
    }
    let mut h = 0
    let mut step = 0
    while step < STEPS {
        let bundles = CONTACTS / LANES
        let mut sub = 0
        while sub < 4 {
            let mut b = 0
            while b < bundles {
                let lane_j = [] as [float]
                let lane_n = [] as [Vec3]
                let lane_a = [] as [integer]
                let lane_b = [] as [integer]
                let mut l = 0
                while l < LANES {
                    let c = b * LANES + l
                    lane_a.push(pair[c * 2])
                    lane_b.push(pair[c * 2 + 1])
                    lane_n.push(normal[c])
                    let rel = vec3_sub(vel[lane_b[l]], vel[lane_a[l]])
                    let vn = vec3_dot(rel, lane_n[l])
                    if vn < 0.0 {
                        lane_j.push(0.0 - vn / (1.0 / mass[lane_a[l]] + 1.0 / mass[lane_b[l]]))
                    } else {
                        lane_j.push(0.0)
                    }
                    l = l + 1
                }
                l = 0
                while l < LANES {
                    let c = b * LANES + l
                    let imp = vec3_scale(lane_n[l], lane_j[l])
                    impulse[c] = vec3_add(impulse[c], imp)
                    vel[lane_a[l]] = vec3_sub(vel[lane_a[l]], vec3_scale(imp, 1.0 / mass[lane_a[l]]))
                    vel[lane_b[l]] = vec3_add(vel[lane_b[l]], vec3_scale(imp, 1.0 / mass[lane_b[l]]))
                    l = l + 1
                }
                l = 0
                while l < LANES {
                    let c = b * LANES + l
                    let rel = vec3_sub(vel[lane_b[l]], vel[lane_a[l]])
                    let vn = vec3_dot(rel, lane_n[l])
                    if vn < 0.0 {
                        let j = 0.0 - vn * 0.1 / (1.0 / mass[lane_a[l]] + 1.0 / mass[lane_b[l]])
                        let imp = vec3_scale(lane_n[l], j)
                        vel[lane_a[l]] = vec3_sub(vel[lane_a[l]], vec3_scale(imp, 1.0 / mass[lane_a[l]]))
                        vel[lane_b[l]] = vec3_add(vel[lane_b[l]], vec3_scale(imp, 1.0 / mass[lane_b[l]]))
                    }
                    l = l + 1
                }
                b = b + 1
            }
            sub = sub + 1
        }
        let mut vsum = 0.0
        i = 0
        while i < BODIES {
            let one = vec3_dot(vel[i], vel[i])
            vsum = vsum + one
            i = i + 1
        }
        h = hash_add(h, float_bits64(vsum))
        let mut c2 = 0
        while c2 < CONTACTS {
            h = hash_add(h, float_bits64(impulse[c2].y))
            c2 = c2 + 1024
        }
        step = step + 1
    }
    h
}

function main() -> integer {
    let state = WideState()
    let mut i = 0
    while i < BODIES {
        let hv = mix64(i ^ 0x3ab1)
        state.vel.push(Vec3((hv & 7) as float * 0.01, 0.0 - 0.5 - ((hv >> 3) & 7) as float * 0.05, 0.0))
        state.mass.push(1.0 + (hv & 7) as float * 0.25)
        i = i + 1
    }
    let mut c = 0
    while c < CONTACTS {
        let hv = mix64(c ^ 0x3ab2)
        state.pair.push(hv & (BODIES - 1))
        state.pair.push((hv >> 16) & (BODIES - 1))
        state.normal.push(vec3_norm(Vec3(((hv >> 24) & 63) as float - 32.0, 1.0, ((hv >> 30) & 63) as float - 32.0)))
        state.impulse.push(Vec3(0.0, 0.0, 0.0))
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
    report("wide", min_time(times), median_time(times), check)
    0
}
