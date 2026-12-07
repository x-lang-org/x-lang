// unproject Kernel — look-at, perspective, cofactor inverse and four
// unprojected points for 131072 cameras.
//
// Mirrors c/unproject.c: the same view-projection build, the same cofactor
// inverse, and the same four NDC corner unprojects folded by float bit
// pattern. Eye/target live in flat float lists so every slot access is
// unchecked, and the matrix math is inlined with fixed arrays so a camera
// costs no class allocations.
import xlib.hash
import xlib.bench
import std.array

const CAMERAS = 131072

class UnprojectState {
    public let mutable eye: [float]
    public let mutable target: [float]
    public new() {
        this.eye = [] as [float]
        this.target = [] as [float]
    }
}

function run(state: UnprojectState) -> integer {
    let eye = state.eye
    let target = state.target
    // mat4_perspective(16.0 / 9.0, 0.875) is constant across cameras.
    let fov = 1.0 / 0.875
    let aspect = 16.0 / 9.0
    let mut proj: [float; 16] = [1.0, 0.0, 0.0, 0.0,
                                 0.0, 1.0, 0.0, 0.0,
                                 0.0, 0.0, 1.0, 0.0,
                                 0.0, 0.0, 0.0, 1.0]
    proj[0] = fov / aspect
    proj[5] = fov
    proj[10] = -1.0
    proj[11] = -1.0
    proj[14] = -2.0
    proj[15] = 0.0
    let mut h = 0
    let mut i = 0
    while i < CAMERAS {
        let bi = i * 3
        let mut ex = 0.0
        let mut ey = 0.0
        let mut ez = 0.0
        let mut cx = 0.0
        let mut cy = 0.0
        let mut cz = 0.0
        unsafe {
            ex = x_list_get_double_unchecked(eye, bi)
            ey = x_list_get_double_unchecked(eye, bi + 1)
            ez = x_list_get_double_unchecked(eye, bi + 2)
            cx = x_list_get_double_unchecked(target, bi)
            cy = x_list_get_double_unchecked(target, bi + 1)
            cz = x_list_get_double_unchecked(target, bi + 2)
        }
        // mat4_look_at((ex,ey,ez), (cx,cy,cz), (0,1,0)), inlined with the
        // same operation order as xlib.vecmath.
        let dx = cx - ex
        let dy = cy - ey
        let dz = cz - ez
        let dl = sqrt(dx * dx + dy * dy + dz * dz)
        let mut fx = 0.0
        let mut fy = 0.0
        let mut fz = 0.0
        if dl < 1e-9 {
            fx = 0.0
            fy = 0.0
            fz = 0.0
        } else {
            let dinv = 1.0 / dl
            fx = dx * dinv
            fy = dy * dinv
            fz = dz * dinv
        }
        // vec3_cross(f, up): up.y is the only nonzero component.
        let sx0 = fy * 0.0 - fz * 1.0
        let sy0 = fz * 0.0 - fx * 0.0
        let sz0 = fx * 1.0 - fy * 0.0
        let sl = sqrt(sx0 * sx0 + sy0 * sy0 + sz0 * sz0)
        let mut sx = 0.0
        let mut sy = 0.0
        let mut sz = 0.0
        if sl < 1e-9 {
            sx = 0.0
            sy = 0.0
            sz = 0.0
        } else {
            let sinv = 1.0 / sl
            sx = sx0 * sinv
            sy = sy0 * sinv
            sz = sz0 * sinv
        }
        // u = vec3_cross(s, f).
        let ux = sy * fz - sz * fy
        let uy = sz * fx - sx * fz
        let uz = sx * fy - sy * fx
        let mut view: [float; 16] = [1.0, 0.0, 0.0, 0.0,
                                     0.0, 1.0, 0.0, 0.0,
                                     0.0, 0.0, 1.0, 0.0,
                                     0.0, 0.0, 0.0, 1.0]
        view[0] = sx
        view[4] = sy
        view[8] = sz
        view[1] = ux
        view[5] = uy
        view[9] = uz
        view[2] = 0.0 - fx
        view[6] = 0.0 - fy
        view[10] = 0.0 - fz
        view[12] = 0.0 - (sx * ex + sy * ey + sz * ez)
        view[13] = 0.0 - (ux * ex + uy * ey + uz * ez)
        view[14] = fx * ex + fy * ey + fz * ez
        // m = mat4_mul(proj, view), same association as xlib.vecmath.
        let mut m: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                  0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        let mut row = 0
        while row < 4 {
            let r4 = row * 4
            let mut col = 0
            while col < 4 {
                m[r4 + col] = proj[r4] * view[col] + proj[r4 + 1] * view[4 + col] + proj[r4 + 2] * view[8 + col] + proj[r4 + 3] * view[12 + col]
                col = col + 1
            }
            row = row + 1
        }
        // mat4_cofactor_inverse(m), inlined with the same operation order.
        let mut inv: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10]
        inv[4] = 0.0 - m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10]
        inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9]
        inv[12] = 0.0 - m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9]
        inv[1] = 0.0 - m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10]
        inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10]
        inv[9] = 0.0 - m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9]
        inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9]
        inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6]
        inv[6] = 0.0 - m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6]
        inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5]
        inv[14] = 0.0 - m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5]
        inv[3] = 0.0 - m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6]
        inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6]
        inv[11] = 0.0 - m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5]
        inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5]
        let det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12]
        let mut i0: [float; 16] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                   0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        if det > -1e-12 and det < 1e-12 {
            // Singular (never hit by the generated cameras): keep zeros.
        } else {
            let inv_det = 1.0 / det
            let mut k = 0
            while k < 16 {
                i0[k] = inv[k] * inv_det
                k = k + 1
            }
        }
        let mut k = 0
        while k < 4 {
            let nx = if (k & 1) != 0 { 1.0 } else { 0.0 - 1.0 }
            let ny = if (k & 2) != 0 { 1.0 } else { 0.0 - 1.0 }
            let wx = i0[0] * nx + i0[4] * ny + i0[8] * 0.5 + i0[12]
            let wy = i0[1] * nx + i0[5] * ny + i0[9] * 0.5 + i0[13]
            let wz = i0[2] * nx + i0[6] * ny + i0[10] * 0.5 + i0[14]
            h = hash_add(h, float_bits64(wx))
            h = hash_add(h, float_bits64(wy))
            h = hash_add(h, float_bits64(wz))
            k = k + 1
        }
        h = hash_add(h, float_bits64(i0[0]))
        h = hash_add(h, float_bits64(i0[5]))
        h = hash_add(h, float_bits64(i0[10]))
        h = hash_add(h, float_bits64(i0[15]))
        i = i + 1
    }
    h
}

function main() -> integer {
    let state = UnprojectState()
    state.eye = array_filled_double(CAMERAS * 3, 0.0)
    state.target = array_filled_double(CAMERAS * 3, 0.0)
    let eye = state.eye
    let target = state.target
    let mut i = 0
    while i < CAMERAS {
        let hv = mix64(i ^ 0xca3a3)
        let b = i * 3
        unsafe {
            x_list_set_double_unchecked(eye, b, (hv & 1023) as float * 0.5 - 256.0)
            x_list_set_double_unchecked(eye, b + 1, ((hv >> 10) & 1023) as float * 0.25 + 8.0)
            x_list_set_double_unchecked(eye, b + 2, ((hv >> 20) & 1023) as float * 0.5 - 128.0)
            x_list_set_double_unchecked(target, b, ((hv >> 30) & 255) as float - 128.0)
            x_list_set_double_unchecked(target, b + 1, ((hv >> 38) & 255) as float - 16.0)
            x_list_set_double_unchecked(target, b + 2, ((hv >> 46) & 255) as float - 128.0)
        }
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
