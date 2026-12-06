// unproject Kernel — look-at, perspective, cofactor inverse and four
// unprojected points for 131072 cameras.
//
// Mirrors c/unproject.c: the same view-projection build, the same cofactor
// inverse, and the same four NDC corner unprojects folded by float bit
// pattern.
import xlib.hash
import xlib.bench
import xlib.vecmath

const CAMERAS = 131072

class UnprojectState {
    public let mutable eye: [Vec3]
    public let mutable target: [Vec3]
    public new() {
        this.eye = [] as [Vec3]
        this.target = [] as [Vec3]
    }
}

function run(state: UnprojectState) -> integer {
    let mut h = 0
    let mut i = 0
    while i < CAMERAS {
        let view = mat4_look_at(state.eye[i], state.target[i], Vec3(0.0, 1.0, 0.0))
        let proj = mat4_perspective(16.0 / 9.0, 0.875)
        let vp = mat4_mul(proj, view)
        let inv = mat4_cofactor_inverse(vp)
        let mut k = 0
        while k < 4 {
            let nx = if (k & 1) != 0 { 1.0 } else { 0.0 - 1.0 }
            let ny = if (k & 2) != 0 { 1.0 } else { 0.0 - 1.0 }
            let m = inv
            let wx = m[0] * nx + m[4] * ny + m[8] * 0.5 + m[12]
            let wy = m[1] * nx + m[5] * ny + m[9] * 0.5 + m[13]
            let wz = m[2] * nx + m[6] * ny + m[10] * 0.5 + m[14]
            h = hash_add(h, float_bits64(wx))
            h = hash_add(h, float_bits64(wy))
            h = hash_add(h, float_bits64(wz))
            k = k + 1
        }
        h = hash_add(h, float_bits64(inv[0]))
        h = hash_add(h, float_bits64(inv[5]))
        h = hash_add(h, float_bits64(inv[10]))
        h = hash_add(h, float_bits64(inv[15]))
        i = i + 1
    }
    h
}

function main() -> integer {
    let state = UnprojectState()
    let mut i = 0
    while i < CAMERAS {
        let hv = mix64(i ^ 0xca3a3)
        state.eye.push(Vec3((hv & 1023) as float * 0.5 - 256.0,
                            ((hv >> 10) & 1023) as float * 0.25 + 8.0,
                            ((hv >> 20) & 1023) as float * 0.5 - 128.0))
        state.target.push(Vec3(((hv >> 30) & 255) as float - 128.0,
                               ((hv >> 38) & 255) as float - 16.0,
                               ((hv >> 46) & 255) as float - 128.0))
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
    report("unproject", min_time(times), median_time(times), check)
    0
}
