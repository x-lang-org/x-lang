// wide Kernel — 4 steps of the 8-lane contact solver: 8192 stacked bodies,
// 12k coloured contacts.
//
// Mirrors c/wide.c: contacts pack into eight-lane bundles, each bundle runs
// warm-start/bias/solve and a relaxed friction pass. Velocities and impulses
// fold by float bit pattern.
//
// State is structure-of-arrays over flat [float]/[integer] lists, and the
// per-bundle lane scratch lives in fixed arrays, so the hot loops run without
// per-bundle list allocations or class objects.
import xlib.hash
import xlib.bench
import xlib.vecmath

const BODIES = 8192
const CONTACTS = 12288
const STEPS = 4
const LANES = 8

class WideState {
    public let mutable vel: [float]
    public let mutable mass: [float]
    public let mutable normal: [float]
    public let mutable impulse: [float]
    public let mutable pair: [integer]
    public new() {
        this.vel = [] as [float]
        this.mass = [] as [float]
        this.normal = [] as [float]
        this.impulse = [] as [float]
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
        vel[i * 3] = (hb & 7) as float * 0.01
        vel[i * 3 + 1] = 0.0 - 0.5 - ((hb >> 3) & 7) as float * 0.05
        vel[i * 3 + 2] = 0.0
        i = i + 1
    }
    i = 0
    while i < CONTACTS {
        impulse[i * 3] = 0.0
        impulse[i * 3 + 1] = 0.0
        impulse[i * 3 + 2] = 0.0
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
                let mut jlanes: [float; 8] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
                let mut l = 0
                while l < LANES {
                    let c = b * LANES + l
                    let ca = pair[c * 2]
                    let cb = pair[c * 2 + 1]
                    let nnx = normal[c * 3]
                    let nny = normal[c * 3 + 1]
                    let nnz = normal[c * 3 + 2]
                    let relx = vel[cb * 3] - vel[ca * 3]
                    let rely = vel[cb * 3 + 1] - vel[ca * 3 + 1]
                    let relz = vel[cb * 3 + 2] - vel[ca * 3 + 2]
                    let vn = relx * nnx + rely * nny + relz * nnz
                    if vn < 0.0 {
                        jlanes[l] = 0.0 - vn / (1.0 / mass[ca] + 1.0 / mass[cb])
                    } else {
                        jlanes[l] = 0.0
                    }
                    l = l + 1
                }
                l = 0
                while l < LANES {
                    let c = b * LANES + l
                    let ca = pair[c * 2]
                    let cb = pair[c * 2 + 1]
                    let j = jlanes[l]
                    let impx = normal[c * 3] * j
                    let impy = normal[c * 3 + 1] * j
                    let impz = normal[c * 3 + 2] * j
                    impulse[c * 3] = impulse[c * 3] + impx
                    impulse[c * 3 + 1] = impulse[c * 3 + 1] + impy
                    impulse[c * 3 + 2] = impulse[c * 3 + 2] + impz
                    let ma = 1.0 / mass[ca]
                    let mb = 1.0 / mass[cb]
                    vel[ca * 3] = vel[ca * 3] - impx * ma
                    vel[ca * 3 + 1] = vel[ca * 3 + 1] - impy * ma
                    vel[ca * 3 + 2] = vel[ca * 3 + 2] - impz * ma
                    vel[cb * 3] = vel[cb * 3] + impx * mb
                    vel[cb * 3 + 1] = vel[cb * 3 + 1] + impy * mb
                    vel[cb * 3 + 2] = vel[cb * 3 + 2] + impz * mb
                    l = l + 1
                }
                l = 0
                while l < LANES {
                    let c = b * LANES + l
                    let ca = pair[c * 2]
                    let cb = pair[c * 2 + 1]
                    let nnx = normal[c * 3]
                    let nny = normal[c * 3 + 1]
                    let nnz = normal[c * 3 + 2]
                    let relx = vel[cb * 3] - vel[ca * 3]
                    let rely = vel[cb * 3 + 1] - vel[ca * 3 + 1]
                    let relz = vel[cb * 3 + 2] - vel[ca * 3 + 2]
                    let vn = relx * nnx + rely * nny + relz * nnz
                    if vn < 0.0 {
                        let j = 0.0 - vn * 0.1 / (1.0 / mass[ca] + 1.0 / mass[cb])
                        let impx = nnx * j
                        let impy = nny * j
                        let impz = nnz * j
                        let ma = 1.0 / mass[ca]
                        let mb = 1.0 / mass[cb]
                        vel[ca * 3] = vel[ca * 3] - impx * ma
                        vel[ca * 3 + 1] = vel[ca * 3 + 1] - impy * ma
                        vel[ca * 3 + 2] = vel[ca * 3 + 2] - impz * ma
                        vel[cb * 3] = vel[cb * 3] + impx * mb
                        vel[cb * 3 + 1] = vel[cb * 3 + 1] + impy * mb
                        vel[cb * 3 + 2] = vel[cb * 3 + 2] + impz * mb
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
            let vx = vel[i * 3]
            let vy = vel[i * 3 + 1]
            let vz = vel[i * 3 + 2]
            let one = vx * vx + vy * vy + vz * vz
            vsum = vsum + one
            i = i + 1
        }
        h = hash_add(h, float_bits64(vsum))
        let mut c2 = 0
        while c2 < CONTACTS {
            h = hash_add(h, float_bits64(impulse[c2 * 3 + 1]))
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
        state.vel.push((hv & 7) as float * 0.01)
        state.vel.push(0.0 - 0.5 - ((hv >> 3) & 7) as float * 0.05)
        state.vel.push(0.0)
        state.mass.push(1.0 + (hv & 7) as float * 0.25)
        i = i + 1
    }
    let mut c = 0
    while c < CONTACTS {
        let hv = mix64(c ^ 0x3ab2)
        state.pair.push(hv & (BODIES - 1))
        state.pair.push((hv >> 16) & (BODIES - 1))
        // vec3_norm of (((hv >> 24) & 63) - 32, 1, ((hv >> 30) & 63) - 32)
        let nx = ((hv >> 24) & 63) as float - 32.0
        let ny = 1.0
        let nz = ((hv >> 30) & 63) as float - 32.0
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
        state.impulse.push(0.0)
        state.impulse.push(0.0)
        state.impulse.push(0.0)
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
