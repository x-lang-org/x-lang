// NAS Parallel Benchmarks 3.3 (serial) -- FT, class S.
// Port of NPB3.3-SER/FT (mainft.f, appft.f, auxfnct.f, fft3d.f, verify.f).
// 64x64x64 grid, 6 iterations, double-precision complex 3-D FFT
// (Swarztrauber Stockham algorithm).
// Complex values are stored as separate real/imaginary float arrays.
// As in the Fortran, compute_initial_conditions writes into a complex
// tmp array, so each u0 value is (tmp[2i-2], tmp[2i-1]).

let ft_nx = 64
let ft_ny = 64
let ft_nz = 64
let ft_nxp = 65
let ft_pi = 3.141592653589793238
let ft_mask = 70368744177663

// xnt: the field; y: auxiliary field; tw: twiddle factors.
let ftxr = array_filled_double(266240, 0.0)
let ftxi = array_filled_double(266240, 0.0)
let ftyr = array_filled_double(266240, 0.0)
let ftyi = array_filled_double(266240, 0.0)
let fttw = array_filled_double(266240, 0.0)

// plane (fftblock+1 by n scratch) and scr (Swarztrauber scratch), 33 x 64.
let ft_plane_r = array_filled_double(2112, 0.0)
let ft_plane_i = array_filled_double(2112, 0.0)
let ft_scr_r = array_filled_double(2112, 0.0)
let ft_scr_i = array_filled_double(2112, 0.0)

// CompExp coefficient tables for each transform direction.
let ft_e1r = array_filled_double(64, 0.0)
let ft_e1i = array_filled_double(64, 0.0)
let ft_e2r = array_filled_double(64, 0.0)
let ft_e2i = array_filled_double(64, 0.0)
let ft_e3r = array_filled_double(64, 0.0)
let ft_e3i = array_filled_double(64, 0.0)

let ft_tmp = array_filled_double(128, 0.0)
let ft_rstarts = array_filled_int(64, 0)
let ft_sum_r = array_filled_double(6, 0.0)
let ft_sum_i = array_filled_double(6, 0.0)

function ft_ilog2(n: integer) -> integer {
    if n == 1 { return 0 }
    let mutable lg = 1
    let mutable nn = 2
    while nn < n {
        nn = nn * 2
        lg = lg + 1
    }
    return lg
}

// a^exponent mod 2^46 (NPB ipow46, randi8 flavour).
function ft_ipow46(a: integer, exponent: integer) -> integer {
    let mutable result = 1
    if exponent == 0 { return result }
    let mutable q = a
    let mutable r = 1
    let mutable n = exponent
    while n > 1 {
        let n2 = n / 2
        if n2 * 2 == n {
            q = (q * q) & ft_mask
            n = n2
        } else {
            r = (r * q) & ft_mask
            n = n - 1
        }
    }
    r = (r * q) & ft_mask
    result = r
    return result
}

// Fill ft_tmp with n uniforms starting from seed x0; returns the new seed.
function ft_vranlc(n: integer, x0: integer, a: integer, d2m46: Float) -> integer {
    let mutable lx = x0
    let mutable i = 0
    while i < n {
        lx = (lx * a) & ft_mask
        ft_tmp[i] = d2m46 * (lx as Float)
        i = i + 1
    }
    return lx
}

// Roots of unity used by the FFT stages.
function ft_compexp(n: integer, er: [Float], ei: [Float]) -> unit {
    let m = ft_ilog2(n)
    er[0] = m as Float
    ei[0] = 0.0
    let mutable ku = 2
    let mutable ln = 1
    let mutable j = 1
    while j <= m {
        let t = ft_pi / (ln as Float)
        let mutable i = 0
        while i < ln {
            let ti = (i as Float) * t
            er[ku + i - 1] = cos(ti)
            ei[ku + i - 1] = sin(ti)
            i = i + 1
        }
        ku = ku + ln
        ln = 2 * ln
        j = j + 1
    }
}

function ft_initial(xr: [Float], xi: [Float], d2m46: Float) -> unit {
    let mutable start = 314159265
    let an0 = ft_ipow46(1220703125, 0)
    start = (start * an0) & ft_mask
    let an = ft_ipow46(1220703125, 2 * 64 * 64)
    ft_rstarts[0] = start
    let mutable k = 2
    while k <= 64 {
        start = (start * an) & ft_mask
        ft_rstarts[k - 1] = start
        k = k + 1
    }
    k = 1
    while k <= 64 {
        let mutable x0 = ft_rstarts[k - 1]
        let mutable j = 1
        while j <= 64 {
            x0 = ft_vranlc(128, x0, 1220703125, d2m46)
            let mutable i = 1
            while i <= 64 {
                let o = (i - 1) + 65 * (j - 1) + 65 * 64 * (k - 1)
                xr[o] = ft_tmp[2 * (i - 1)]
                xi[o] = ft_tmp[2 * (i - 1) + 1]
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

// One Stockham FFT stage pair on x(j, col) = xr[xbase + (j-1) + xd1*(col-1)].
// vlen transforms of length n are done at once; scr uses a fixed stride 33.
function ft_swarztrauber(sign: integer, m: integer, vlen: integer, n: integer,
                         xr: [Float], xi: [Float], xbase: integer, xd1: integer,
                         exr: [Float], exi: [Float]) -> unit {
    let n1 = n / 2
    let mutable lj = 1
    let mutable li = 1
    let mutable t = 0
    while t < m {
        li = li * 2
        t = t + 1
    }
    let mutable l = 1
    while l <= m {
        let mutable lk = lj
        lj = 2 * lk
        li = li / 2
        let ku = li + 1
        // x -> scr
        let mutable i = 0
        while i < li {
            let i11 = i * lk + 1
            let i12 = i11 + n1
            let i21 = i * lj + 1
            let i22 = i21 + lk
            let mutable u1r = exr[ku + i - 1]
            let mutable u1i = exi[ku + i - 1]
            if sign < 1 { u1i = 0.0 - u1i }
            let mutable k = 0
            while k < lk {
                let mutable j = 1
                while j <= vlen {
                    let o1 = xbase + (j - 1) + xd1 * (i11 + k - 1)
                    let o2 = xbase + (j - 1) + xd1 * (i12 + k - 1)
                    let x11r = xr[o1]
                    let x11i = xi[o1]
                    let x21r = xr[o2]
                    let x21i = xi[o2]
                    let dr = x11r - x21r
                    let di = x11i - x21i
                    let s1 = (j - 1) + 33 * (i21 + k - 1)
                    let s2 = (j - 1) + 33 * (i22 + k - 1)
                    ft_scr_r[s1] = x11r + x21r
                    ft_scr_i[s1] = x11i + x21i
                    ft_scr_r[s2] = u1r * dr - u1i * di
                    ft_scr_i[s2] = u1r * di + u1i * dr
                    j = j + 1
                }
                k = k + 1
            }
            i = i + 1
        }
        if l == m {
            // final half-stage copies scr back into x
            let mutable k2 = 1
            while k2 <= n {
                let mutable j2 = 1
                while j2 <= vlen {
                    let xo = xbase + (j2 - 1) + xd1 * (k2 - 1)
                    let so = (j2 - 1) + 33 * (k2 - 1)
                    xr[xo] = ft_scr_r[so]
                    xi[xo] = ft_scr_i[so]
                    j2 = j2 + 1
                }
                k2 = k2 + 1
            }
        } else {
            // scr -> x
            lk = lj
            lj = 2 * lk
            li = li / 2
            let ku2 = li + 1
            let mutable i2 = 0
            while i2 < li {
                let i11 = i2 * lk + 1
                let i12 = i11 + n1
                let i21 = i2 * lj + 1
                let i22 = i21 + lk
                let mutable u1r = exr[ku2 + i2 - 1]
                let mutable u1i = exi[ku2 + i2 - 1]
                if sign < 1 { u1i = 0.0 - u1i }
                let mutable k2 = 0
                while k2 < lk {
                    let mutable j2 = 1
                    while j2 <= vlen {
                        let s1 = (j2 - 1) + 33 * (i11 + k2 - 1)
                        let s2 = (j2 - 1) + 33 * (i12 + k2 - 1)
                        let x11r = ft_scr_r[s1]
                        let x11i = ft_scr_i[s1]
                        let x21r = ft_scr_r[s2]
                        let x21i = ft_scr_i[s2]
                        let dr = x11r - x21r
                        let di = x11i - x21i
                        let o1 = xbase + (j2 - 1) + xd1 * (i21 + k2 - 1)
                        let o2 = xbase + (j2 - 1) + xd1 * (i22 + k2 - 1)
                        xr[o1] = x11r + x21r
                        xi[o1] = x11i + x21i
                        xr[o2] = u1r * dr - u1i * di
                        xi[o2] = u1r * di + u1i * dr
                        j2 = j2 + 1
                    }
                    k2 = k2 + 1
                }
                i2 = i2 + 1
            }
        }
        l = l + 2
    }
}

// Three-dimensional complex FFT of xr/xi into outr/outi (may alias xr/xi).
function ft_fftxyz(sign: integer, xr: [Float], xi: [Float],
                   outr: [Float], outi: [Float],
                   e1r: [Float], e1i: [Float], e2r: [Float], e2i: [Float],
                   e3r: [Float], e3i: [Float]) -> unit {
    let blkp = 33
    // X direction: gather x lines into plane, transform, scatter back.
    let mutable kx = 1
    while kx <= ft_nz {
        let mutable bxs = 1
        while bxs <= ft_ny {
            let mutable bxe = bxs + 31
            if bxe > ft_ny { bxe = ft_ny }
            let len = bxe - bxs + 1
            let mutable jx = bxs
            while jx <= bxe {
                let mutable ix = 1
                while ix <= ft_nx {
                    let xo = (ix - 1) + ft_nxp * (jx - 1) + ft_nxp * ft_ny * (kx - 1)
                    let po = (jx - bxs) + blkp * (ix - 1)
                    ft_plane_r[po] = xr[xo]
                    ft_plane_i[po] = xi[xo]
                    ix = ix + 1
                }
                jx = jx + 1
            }
            ft_swarztrauber(sign, 6, len, ft_nx, ft_plane_r, ft_plane_i, 0, blkp, e1r, e1i)
            jx = bxs
            while jx <= bxe {
                let mutable ix2 = 1
                while ix2 <= ft_nx {
                    let xo = (ix2 - 1) + ft_nxp * (jx - 1) + ft_nxp * ft_ny * (kx - 1)
                    let po = (jx - bxs) + blkp * (ix2 - 1)
                    xr[xo] = ft_plane_r[po]
                    xi[xo] = ft_plane_i[po]
                    ix2 = ix2 + 1
                }
                jx = jx + 1
            }
            bxs = bxs + 32
        }
        kx = kx + 1
    }
    // Y direction: transform in place along the second axis.
    kx = 1
    while kx <= ft_nz {
        let mutable bys = 1
        while bys <= ft_nx {
            let mutable bye = bys + 31
            if bye > ft_nx { bye = ft_nx }
            let len = bye - bys + 1
            let xbase = (bys - 1) + ft_nxp * ft_ny * (kx - 1)
            ft_swarztrauber(sign, 6, len, ft_ny, xr, xi, xbase, ft_nxp, e2r, e2i)
            bys = bys + 32
        }
        kx = kx + 1
    }
    // Z direction: transform along the third axis, write into out.
    kx = 1
    while kx <= ft_ny {
        let mutable bzs = 1
        while bzs <= ft_nx {
            let mutable bze = bzs + 31
            if bze > ft_nx { bze = ft_nx }
            let len = bze - bzs + 1
            let mutable iz = 1
            while iz <= ft_nz {
                let mutable jz = bzs
                while jz <= bze {
                    let xo = (jz - 1) + ft_nxp * (kx - 1) + ft_nxp * ft_ny * (iz - 1)
                    let po = (jz - bzs) + blkp * (iz - 1)
                    ft_plane_r[po] = xr[xo]
                    ft_plane_i[po] = xi[xo]
                    jz = jz + 1
                }
                iz = iz + 1
            }
            ft_swarztrauber(sign, 6, len, ft_nz, ft_plane_r, ft_plane_i, 0, blkp, e3r, e3i)
            iz = 0
            while iz < ft_nz {
                let mutable jz2 = bzs
                while jz2 <= bze {
                    let po = (jz2 - bzs) + blkp * iz
                    let oo = (jz2 - 1) + ft_nxp * (kx - 1) + ft_nxp * ft_ny * iz
                    outr[oo] = ft_plane_r[po]
                    outi[oo] = ft_plane_i[po]
                    jz2 = jz2 + 1
                }
                iz = iz + 1
            }
            bzs = bzs + 32
        }
        kx = kx + 1
    }
}

// y = y * twiddle; x = y.
function ft_evolve(xr: [Float], xi: [Float], yr: [Float], yi: [Float], tw: [Float]) -> unit {
    let mutable i = 1
    while i <= ft_nz {
        let mutable k = 1
        while k <= ft_ny {
            let mutable j = 1
            while j <= ft_nx {
                let o = (j - 1) + ft_nxp * (k - 1) + ft_nxp * ft_ny * (i - 1)
                let w = tw[o]
                yr[o] = yr[o] * w
                yi[o] = yi[o] * w
                xr[o] = yr[o]
                xi[o] = yi[o]
                j = j + 1
            }
            k = k + 1
        }
        i = i + 1
    }
}

function ft_checksum(iter: integer) -> unit {
    let mutable sr = 0.0
    let mutable si = 0.0
    let mutable i = 1
    while i <= 1024 {
        let ii = i % 64
        let ji = (3 * i) % 64
        let ki = (5 * i) % 64
        let o = ii + 65 * ji + 65 * 64 * ki
        sr = sr + ftxr[o]
        si = si + ftxi[o]
        i = i + 1
    }
    sr = sr / 262144.0
    si = si / 262144.0
    ft_sum_r[iter - 1] = sr
    ft_sum_i[iter - 1] = si
    println(" T =" + to_string(iter) + "     Checksum = " + format_float(sr, 12) + " " + format_float(si, 12))
}

// Compare stored checksums with the class-S reference values.
function ft_verify() -> integer {
    let epsilon = 1.0e-12
    let mutable ok = 1
    let mutable kt = 1
    while kt <= 6 {
        let mutable cr = 0.0
        let mutable ci = 0.0
        if kt == 1 { cr = 554.6087004964; ci = 484.5363331978 }
        else if kt == 2 { cr = 554.6385409189; ci = 486.5304269511 }
        else if kt == 3 { cr = 554.6148406171; ci = 488.3910722336 }
        else if kt == 4 { cr = 554.5423607415; ci = 490.1273169046 }
        else if kt == 5 { cr = 554.4255039624; ci = 491.7475857993 }
        else { cr = 554.2683411902; ci = 493.2597244941 }
        let dr = ft_sum_r[kt - 1] - cr
        let di = ft_sum_i[kt - 1] - ci
        let err = sqrt((dr * dr + di * di) / (cr * cr + ci * ci))
        if !(err <= epsilon) { ok = 0 }
        kt = kt + 1
    }
    if ok == 1 {
        println(" Verification test for FT successful")
    } else {
        println(" Verification test for FT failed")
    }
    return ok
}

function main() -> integer {
    let mutable d2m46 = 1.0
    let mutable e = 0
    while e < 46 {
        d2m46 = d2m46 * 0.5
        e = e + 1
    }
    println(" NAS Parallel Benchmarks (NPB3.3-SER) - FT Benchmark")
    println("")
    println(" Size                :   64x  64x  64")
    println(" Iterations          :              6")
    println("")
    // Warm-up transform (results are recomputed below).
    ft_initial(ftxr, ftxi, d2m46)
    ft_compexp(64, ft_e1r, ft_e1i)
    ft_compexp(64, ft_e2r, ft_e2i)
    ft_compexp(64, ft_e3r, ft_e3i)
    ft_fftxyz(1, ftxr, ftxi, ftyr, ftyi, ft_e1r, ft_e1i, ft_e2r, ft_e2i, ft_e3r, ft_e3i)
    // Twiddle factors: exp(ap*(jj^2 + kk^2 + ii^2)).
    let pi2 = ft_pi * ft_pi
    let ap = (0.0 - 4.0) * 0.000001 * pi2
    let mutable zi = 1
    while zi <= ft_nz {
        let ii = (zi - 1) - ((zi - 1) / 32) * 64
        let ii2 = ii * ii
        let mutable yi = 1
        while yi <= ft_ny {
            let kk = (yi - 1) - ((yi - 1) / 32) * 64
            let ik2 = ii2 + kk * kk
            let mutable xi2 = 1
            while xi2 <= ft_nx {
                let jj = (xi2 - 1) - ((xi2 - 1) / 32) * 64
                let o = (xi2 - 1) + 65 * (yi - 1) + 65 * 64 * (zi - 1)
                fttw[o] = exp(ap * ((jj * jj + ik2) as Float))
                xi2 = xi2 + 1
            }
            yi = yi + 1
        }
        zi = zi + 1
    }
    // Initial data and its forward transform.
    ft_initial(ftxr, ftxi, d2m46)
    ft_fftxyz(1, ftxr, ftxi, ftyr, ftyi, ft_e1r, ft_e1i, ft_e2r, ft_e2i, ft_e3r, ft_e3i)
    // Timed iterations.
    let mutable kt = 1
    while kt <= 6 {
        ft_evolve(ftxr, ftxi, ftyr, ftyi, fttw)
        ft_fftxyz(0 - 1, ftxr, ftxi, ftxr, ftxi, ft_e1r, ft_e1i, ft_e2r, ft_e2i, ft_e3r, ft_e3i)
        ft_checksum(kt)
        kt = kt + 1
    }
    let ok = ft_verify()
    if ok == 1 {
        println(" Verification = SUCCESSFUL")
    } else {
        println(" Verification = UNSUCCESSFUL")
    }
    return 0
}
