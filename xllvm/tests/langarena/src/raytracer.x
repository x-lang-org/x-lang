// LangArena: Etc::TextRaytracer (port of text_raytracer.c, MIT).  Three
// spheres and one light, 800x800 pixels, 100+20 identical runs; each run
// sums the ASCII byte of every pixel's character (23009504).
import helper

let tr_w = 800
let tr_h = 800
let tr_cx = array_filled_double(3, 0.0)
let tr_cy = array_filled_double(3, 0.0)
let tr_cz = array_filled_double(3, 0.0)
let tr_rad = array_filled_double(3, 0.0)
let tr_cr = array_filled_double(3, 0.0)
let tr_cg = array_filled_double(3, 0.0)
let tr_cb = array_filled_double(3, 0.0)
let tr_lx = 0.7
let tr_ly = -1.0
let tr_lz = 1.7

function tr_inv_mag(vx: Float, vy: Float, vz: Float) -> Float {
    let d = vx * vx + vy * vy + vz * vz
    let m = sqrt(d)
    if m == 0.0 { return 0.0 }
    return 1.0 / m
}

function tr_intersect(k: integer, dx: Float, dy: Float, dz: Float) -> Float {
    let lx = tr_cx[k]
    let ly = tr_cy[k]
    let lz = tr_cz[k]
    let tca = lx * dx + ly * dy + lz * dz
    if tca < 0.0 { return -1.0 }
    let d2 = (lx * lx + ly * ly + lz * lz) - tca * tca
    let r = tr_rad[k]
    let r2 = r * r
    if d2 > r2 { return -1.0 }
    let thc = sqrt(r2 - d2)
    let t0 = tca - thc
    if t0 > 10000.0 { return -1.0 }
    return t0
}

function main() -> integer {
    tr_cx[0] = -1.0
    tr_cy[0] = 0.0
    tr_cz[0] = 3.0
    tr_rad[0] = 0.3
    tr_cr[0] = 1.0
    tr_cg[0] = 0.0
    tr_cb[0] = 0.0
    tr_cx[1] = 0.0
    tr_cy[1] = 0.0
    tr_cz[1] = 3.0
    tr_rad[1] = 0.8
    tr_cr[1] = 0.0
    tr_cg[1] = 1.0
    tr_cb[1] = 0.0
    tr_cx[2] = 1.0
    tr_cy[2] = 0.0
    tr_cz[2] = 3.0
    tr_rad[2] = 0.4
    tr_cr[2] = 0.0
    tr_cg[2] = 0.0
    tr_cb[2] = 1.0
    let fw = tr_w as Float
    let fh = tr_h as Float
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        let mutable iteration_result = 0
        let mutable j = 0
        while j < tr_h {
            let fj = j as Float
            let mutable i = 0
            while i < tr_w {
                let fi = i as Float
                let dx0 = (fi - fw / 2.0) / fw
                let dy0 = (fj - fh / 2.0) / fh
                let s = tr_inv_mag(dx0, dy0, 1.0)
                let dx = dx0 * s
                let dy = dy0 * s
                let dz = 1.0 * s
                let mutable tval = -1.0
                let mutable hit = -1
                let mutable k = 0
                while k < 3 {
                    let ti = tr_intersect(k, dx, dy, dz)
                    if ti >= 0.0 {
                        tval = ti
                        hit = k
                        k = 3
                    } else {
                        k = k + 1
                    }
                }
                let mutable pixel = 32
                if hit >= 0 && tval >= 0.0 {
                    let pix = 0.0 + dx * tval
                    let piy = 0.0 + dy * tval
                    let piz = 0.0 + dz * tval
                    let nx0 = pix - tr_cx[hit]
                    let ny0 = piy - tr_cy[hit]
                    let nz0 = piz - tr_cz[hit]
                    let ns = tr_inv_mag(nx0, ny0, nz0)
                    let nx = nx0 * ns
                    let ny = ny0 * ns
                    let nz = nz0 * ns
                    let ldx0 = tr_lx - pix
                    let ldy0 = tr_ly - piy
                    let ldz0 = tr_lz - piz
                    let ls = tr_inv_mag(ldx0, ldy0, ldz0)
                    let ldx = ldx0 * ls
                    let ldy = ldy0 * ls
                    let ldz = ldz0 * ls
                    let lam1 = ldx * nx + ldy * ny + ldz * nz
                    let mutable lam2 = lam1
                    if lam2 < 0.0 { lam2 = 0.0 }
                    if lam2 > 1.0 { lam2 = 1.0 }
                    let lc_r = 1.0 * (lam2 * 0.5)
                    let lc_g = 1.0 * (lam2 * 0.5)
                    let lc_b = 1.0 * (lam2 * 0.5)
                    let oc_r = tr_cr[hit] * 0.3
                    let oc_g = tr_cg[hit] * 0.3
                    let oc_b = tr_cb[hit] * 0.3
                    let col =
                        ((lc_r + oc_r) + (lc_g + oc_g) + (lc_b + oc_b)) / 3.0
                    let mutable idx = (col * 6.0) as integer
                    if idx < 0 { idx = 0 }
                    if idx >= 6 { idx = 5 }
                    if idx == 0 { pixel = 46 }
                    else if idx == 1 { pixel = 45 }
                    else if idx == 2 { pixel = 43 }
                    else if idx == 3 { pixel = 42 }
                    else if idx == 4 { pixel = 88 }
                    else { pixel = 77 }
                }
                iteration_result = iteration_result + pixel
                i = i + 1
            }
            j = j + 1
        }
        total = u32(total + iteration_result)
        run = run + 1
    }
    print_checksum(total)
    return 0
}
