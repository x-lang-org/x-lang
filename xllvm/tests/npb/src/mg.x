// NAS Parallel Benchmarks 3.3 (serial) -- MG, class S.
// Port of NPB3.3-SER/MG/mg.f.  32x32x32 fine grid with ghosts (34^3),
// lm = 5 levels, 4 V-cycle iterations.
// Arrays for all levels are concatenated: level offsets mg_ir[k].

let mg_mask = 70368744177663
let mg_nr = 46480
let mg_nv = 39304

let mg_u = array_filled_double(46480, 0.0)
let mg_v = array_filled_double(39304, 0.0)
let mg_r = array_filled_double(46480, 0.0)
let mg_a = array_filled_double(4, 0.0)
let mg_c = array_filled_double(4, 0.0)

let mg_ng1 = array_filled_int(6, 0)
let mg_ng2 = array_filled_int(6, 0)
let mg_ng3 = array_filled_int(6, 0)
let mg_m1 = array_filled_int(6, 0)
let mg_m2 = array_filled_int(6, 0)
let mg_m3 = array_filled_int(6, 0)
let mg_ir = array_filled_int(6, 0)

// line scratch (Fortran r1/r2/u1/u2/x1/y1/z1/z2/z3, length m)
let mg_s1 = array_filled_double(80, 0.0)
let mg_s2 = array_filled_double(80, 0.0)
let mg_s3 = array_filled_double(80, 0.0)
let mg_s4 = array_filled_double(80, 0.0)
let mg_x1 = array_filled_double(80, 0.0)
let mg_y1 = array_filled_double(80, 0.0)
let mg_z1 = array_filled_double(80, 0.0)
let mg_z2 = array_filled_double(80, 0.0)
let mg_z3 = array_filled_double(80, 0.0)

// zran3 candidate lists: index i*2+ind, i = 0..9
let mg_ten = array_filled_double(20, 0.0)
let mg_j1 = array_filled_int(20, 0)
let mg_j2 = array_filled_int(20, 0)
let mg_j3 = array_filled_int(20, 0)
let mg_jg0 = array_filled_int(20, 0)
let mg_jg1 = array_filled_int(20, 0)
let mg_jg2 = array_filled_int(20, 0)
let mg_jg3 = array_filled_int(20, 0)

let mg_res = array_filled_double(2, 0.0)

function mg_randlc(x: integer, a: integer) -> integer {
    return (x * a) & mg_mask
}

// power(a, n) as in mg.f (all seeds stay integer-valued).
function mg_power(a: integer, n: integer) -> integer {
    let mutable p = 1
    let mutable nj = n
    let mutable aj = a
    while nj != 0 {
        if nj % 2 == 1 { p = mg_randlc(p, aj) }
        aj = mg_randlc(aj, aj)
        nj = nj / 2
    }
    return p
}

function mg_setup() -> unit {
    mg_ng1[5] = 32
    mg_ng2[5] = 32
    mg_ng3[5] = 32
    let mutable ax = 1
    while ax <= 3 {
        let mutable kk = 4
        while kk >= 1 {
            if ax == 1 { mg_ng1[kk] = mg_ng1[kk + 1] / 2 }
            else if ax == 2 { mg_ng2[kk] = mg_ng2[kk + 1] / 2 }
            else { mg_ng3[kk] = mg_ng3[kk + 1] / 2 }
            kk = kk - 1
        }
        ax = ax + 1
    }
    let mutable k = 5
    while k >= 1 {
        mg_m1[k] = 2 + mg_ng1[k]
        mg_m2[k] = 2 + mg_ng2[k]
        mg_m3[k] = 2 + mg_ng3[k]
        k = k - 1
    }
    mg_ir[5] = 0
    let mutable j = 4
    while j >= 1 {
        mg_ir[j] = mg_ir[j + 1] + mg_m1[j + 1] * mg_m2[j + 1] * mg_m3[j + 1]
        j = j - 1
    }
}

function mg_zero3(z: [Float], base: integer, n1: integer, n2: integer, n3: integer) -> unit {
    let total = n1 * n2 * n3
    let mutable i = 0
    while i < total {
        z[base + i] = 0.0
        i = i + 1
    }
}

function mg_comm3(z: [Float], base: integer, n1: integer, n2: integer, n3: integer) -> unit {
    let mutable i3 = 2
    while i3 <= n3 - 1 {
        let mutable i2 = 2
        while i2 <= n2 - 1 {
            let lo = base + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
            z[lo] = z[lo + (n1 - 2)]
            z[lo + (n1 - 1)] = z[lo + 1]
            i2 = i2 + 1
        }
        i3 = i3 + 1
    }
    i3 = 2
    while i3 <= n3 - 1 {
        let mutable i1 = 1
        while i1 <= n1 {
            let o = base + (i1 - 1) + (i3 - 1) * n1 * n2
            z[o] = z[o + (n2 - 2) * n1]
            z[o + (n2 - 1) * n1] = z[o + n1]
            i1 = i1 + 1
        }
        i3 = i3 + 1
    }
    let mutable i2b = 1
    while i2b <= n2 {
        let mutable i1b = 1
        while i1b <= n1 {
            let o = base + (i1b - 1) + (i2b - 1) * n1
            z[o] = z[o + (n3 - 2) * n1 * n2]
            z[o + (n3 - 1) * n1 * n2] = z[o + n1 * n2]
            i1b = i1b + 1
        }
        i2b = i2b + 1
    }
}

// u = u + C r  (smoother), then boundary exchange.
function mg_psinv(k: integer) -> unit {
    let n1 = mg_m1[k]
    let n2 = mg_m2[k]
    let n3 = mg_m3[k]
    let ub = mg_ir[k]
    let rb = mg_ir[k]
    let c0 = mg_c[0]
    let c1 = mg_c[1]
    let c2 = mg_c[2]
    let mutable i3 = 2
    while i3 <= n3 - 1 {
        let mutable i2 = 2
        while i2 <= n2 - 1 {
            let mutable i1 = 1
            while i1 <= n1 {
                let o = rb + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                mg_s1[i1 - 1] = mg_r[o - n1] + mg_r[o + n1] + mg_r[o - n1 * n2] + mg_r[o + n1 * n2]
                mg_s2[i1 - 1] = mg_r[o - n1 - n1 * n2] + mg_r[o + n1 - n1 * n2] + mg_r[o - n1 + n1 * n2] + mg_r[o + n1 + n1 * n2]
                i1 = i1 + 1
            }
            i1 = 2
            while i1 <= n1 - 1 {
                let o = ub + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                let ro = rb + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                mg_u[o] = mg_u[o] + c0 * mg_r[ro] + c1 * (mg_r[ro - 1] + mg_r[ro + 1] + mg_s1[i1 - 1]) + c2 * (mg_s2[i1 - 1] + mg_s1[i1 - 2] + mg_s1[i1])
                i1 = i1 + 1
            }
            i2 = i2 + 1
        }
        i3 = i3 + 1
    }
    mg_comm3(mg_u, ub, n1, n2, n3)
}

// r = v - A u on level k.  v may alias r (coarse-grid calls).
function mg_resid(u: [Float], v: [Float], r: [Float], ub: integer, vb: integer, rb: integer, k: integer) -> unit {
    let n1 = mg_m1[k]
    let n2 = mg_m2[k]
    let n3 = mg_m3[k]
    let a0 = mg_a[0]
    let a2 = mg_a[2]
    let a3 = mg_a[3]
    let mutable i3 = 2
    while i3 <= n3 - 1 {
        let mutable i2 = 2
        while i2 <= n2 - 1 {
            let mutable i1 = 1
            while i1 <= n1 {
                let o = ub + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                mg_s3[i1 - 1] = u[o - n1] + u[o + n1] + u[o - n1 * n2] + u[o + n1 * n2]
                mg_s4[i1 - 1] = u[o - n1 - n1 * n2] + u[o + n1 - n1 * n2] + u[o - n1 + n1 * n2] + u[o + n1 + n1 * n2]
                i1 = i1 + 1
            }
            i1 = 2
            while i1 <= n1 - 1 {
                let o = ub + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                let vo = vb + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                let ro = rb + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                r[ro] = v[vo] - a0 * u[o] - a2 * (mg_s4[i1 - 1] + mg_s3[i1 - 2] + mg_s3[i1]) - a3 * (mg_s4[i1 - 2] + mg_s4[i1])
                i1 = i1 + 1
            }
            i2 = i2 + 1
        }
        i3 = i3 + 1
    }
    mg_comm3(r, rb, n1, n2, n3)
}

// Restrict level k residual into level k-1 (trilinear FE projection).
function mg_rprj3(k: integer) -> unit {
    let m1k = mg_m1[k]
    let m2k = mg_m2[k]
    let m3k = mg_m3[k]
    let j = k - 1
    let m1j = mg_m1[j]
    let m2j = mg_m2[j]
    let m3j = mg_m3[j]
    let rb = mg_ir[k]
    let sb = mg_ir[j]
    let mutable d1 = 1
    if m1k == 3 { d1 = 2 }
    let mutable d2 = 1
    if m2k == 3 { d2 = 2 }
    let mutable d3 = 1
    if m3k == 3 { d3 = 2 }
    let mutable j3 = 2
    while j3 <= m3j - 1 {
        let i3 = 2 * j3 - d3
        let mutable j2 = 2
        while j2 <= m2j - 1 {
            let i2 = 2 * j2 - d2
            let mutable j1 = 2
            while j1 <= m1j {
                let i1 = 2 * j1 - d1
                let oB = rb + (i1 - 2) + (i2 - 2) * m1k + (i3 - 1) * m1k * m2k
                mg_x1[i1 - 2] = mg_r[oB] + mg_r[oB + 2 * m1k] + mg_r[oB + m1k - m1k * m2k] + mg_r[oB + m1k + m1k * m2k]
                mg_y1[i1 - 2] = mg_r[oB - m1k * m2k] + mg_r[oB + m1k * m2k] + mg_r[oB + 2 * m1k - m1k * m2k] + mg_r[oB + 2 * m1k + m1k * m2k]
                j1 = j1 + 1
            }
            j1 = 2
            while j1 <= m1j - 1 {
                let i1 = 2 * j1 - d1
                let oC = rb + (i1 - 1) + (i2 - 1) * m1k + (i3 - 1) * m1k * m2k
                let y2 = mg_r[oC - m1k - m1k * m2k] + mg_r[oC - m1k + m1k * m2k] + mg_r[oC + m1k - m1k * m2k] + mg_r[oC + m1k + m1k * m2k]
                let x2 = mg_r[oC - m1k] + mg_r[oC + m1k] + mg_r[oC - m1k * m2k] + mg_r[oC + m1k * m2k]
                let so = sb + (j1 - 1) + (j2 - 1) * m1j + (j3 - 1) * m1j * m2j
                mg_r[so] = 0.5 * mg_r[oC] + 0.25 * (mg_r[oC - 1] + mg_r[oC + 1] + x2) + 0.125 * (mg_x1[i1 - 2] + mg_x1[i1] + y2) + 0.0625 * (mg_y1[i1 - 2] + mg_y1[i1])
                j1 = j1 + 1
            }
            j2 = j2 + 1
        }
        j3 = j3 + 1
    }
    mg_comm3(mg_r, sb, m1j, m2j, m3j)
}

// u(level k) += trilinear interpolation of z(level k-1).
function mg_interp(z: [Float], zb: integer, k: integer) -> unit {
    let j = k - 1
    let mm1 = mg_m1[j]
    let mm2 = mg_m2[j]
    let mm3 = mg_m3[j]
    let n1 = mg_m1[k]
    let n2 = mg_m2[k]
    let n3 = mg_m3[k]
    let ub = mg_ir[k]
    let mutable i3 = 1
    while i3 <= mm3 - 1 {
        let mutable i2 = 1
        while i2 <= mm2 - 1 {
            let mutable i1 = 1
            while i1 <= mm1 {
                let o = zb + (i1 - 1) + (i2 - 1) * mm1 + (i3 - 1) * mm1 * mm2
                mg_z1[i1 - 1] = z[o + mm1] + z[o]
                mg_z2[i1 - 1] = z[o + mm1 * mm2] + z[o]
                mg_z3[i1 - 1] = z[o + mm1 + mm1 * mm2] + z[o + mm1 * mm2] + mg_z1[i1 - 1]
                i1 = i1 + 1
            }
            i1 = 1
            while i1 <= mm1 - 1 {
                let a1 = 2 * i1 - 1
                let a2 = 2 * i1
                let b1 = 2 * i2 - 1
                let b2 = 2 * i2
                let c1 = 2 * i3 - 1
                let c2 = 2 * i3
                let oo = zb + (i1 - 1) + (i2 - 1) * mm1 + (i3 - 1) * mm1 * mm2
                let o11 = ub + (a1 - 1) + (b1 - 1) * n1 + (c1 - 1) * n1 * n2
                mg_u[o11] = mg_u[o11] + z[oo]
                let o21 = ub + (a2 - 1) + (b1 - 1) * n1 + (c1 - 1) * n1 * n2
                mg_u[o21] = mg_u[o21] + 0.5 * (z[oo + 1] + z[oo])
                let o12 = ub + (a1 - 1) + (b2 - 1) * n1 + (c1 - 1) * n1 * n2
                mg_u[o12] = mg_u[o12] + 0.5 * mg_z1[i1 - 1]
                let o22 = ub + (a2 - 1) + (b2 - 1) * n1 + (c1 - 1) * n1 * n2
                mg_u[o22] = mg_u[o22] + 0.25 * (mg_z1[i1 - 1] + mg_z1[i1])
                let o13 = ub + (a1 - 1) + (b1 - 1) * n1 + (c2 - 1) * n1 * n2
                mg_u[o13] = mg_u[o13] + 0.5 * mg_z2[i1 - 1]
                let o23 = ub + (a2 - 1) + (b1 - 1) * n1 + (c2 - 1) * n1 * n2
                mg_u[o23] = mg_u[o23] + 0.25 * (mg_z2[i1 - 1] + mg_z2[i1])
                let o14 = ub + (a1 - 1) + (b2 - 1) * n1 + (c2 - 1) * n1 * n2
                mg_u[o14] = mg_u[o14] + 0.25 * mg_z3[i1 - 1]
                let o24 = ub + (a2 - 1) + (b2 - 1) * n1 + (c2 - 1) * n1 * n2
                mg_u[o24] = mg_u[o24] + 0.125 * (mg_z3[i1 - 1] + mg_z3[i1])
                i1 = i1 + 1
            }
            i2 = i2 + 1
        }
        i3 = i3 + 1
    }
}

function mg_bubble(ind: integer) -> unit {
    let mutable i = 0
    while i < 9 {
        let a = i * 2 + ind
        let b = (i + 1) * 2 + ind
        let mutable go = 0
        if ind == 1 {
            if mg_ten[a] > mg_ten[b] { go = 1 } else { return }
        } else {
            if mg_ten[a] < mg_ten[b] { go = 1 } else { return }
        }
        if go == 1 {
            let tv = mg_ten[b]
            mg_ten[b] = mg_ten[a]
            mg_ten[a] = tv
            let t1 = mg_j1[b]
            mg_j1[b] = mg_j1[a]
            mg_j1[a] = t1
            let t2 = mg_j2[b]
            mg_j2[b] = mg_j2[a]
            mg_j2[a] = t2
            let t3 = mg_j3[b]
            mg_j3[b] = mg_j3[a]
            mg_j3[a] = t3
        }
        i = i + 1
    }
}

function mg_norm2u3(r: [Float], base: integer, n1: integer, n2: integer, n3: integer, dn: Float) -> unit {
    let mutable s = 0.0
    let mutable rnmu = 0.0
    let mutable i3 = 2
    while i3 <= n3 - 1 {
        let mutable i2 = 2
        while i2 <= n2 - 1 {
            let mutable i1 = 2
            while i1 <= n1 - 1 {
                let o = base + (i1 - 1) + (i2 - 1) * n1 + (i3 - 1) * n1 * n2
                let v = r[o]
                s = s + v * v
                let av = fabs(v)
                if av > rnmu { rnmu = av }
                i1 = i1 + 1
            }
            i2 = i2 + 1
        }
        i3 = i3 + 1
    }
    mg_res[0] = sqrt(s / dn)
    mg_res[1] = rnmu
}

function mg_zran3(d2m46: Float) -> unit {
    let a7 = 1220703125
    let nx = 32
    let ny = 32
    let a1 = mg_power(a7, nx)
    let a2 = mg_power(a7, nx * ny)
    mg_zero3(mg_v, 0, 34, 34, 34)
    let is1 = 2
    let is2 = 2
    let is3 = 2
    let ie1 = 33
    let ie2 = 33
    let ie3 = 33
    let i0 = is1 - 2 + nx * (is2 - 2 + ny * (is3 - 2))
    let ai = mg_power(a7, i0)
    let d1 = ie1 - is1 + 1
    let e2 = ie2 - is2 + 2
    let e3 = ie3 - is3 + 2
    let mutable x0 = 314159265
    x0 = mg_randlc(x0, ai)
    let mutable i3 = 2
    while i3 <= e3 {
        let mutable x1 = x0
        let mutable i2 = 2
        while i2 <= e2 {
            let mutable lx = x1
            let base = 1 + 34 * (i2 - 1) + 34 * 34 * (i3 - 1)
            let mutable p = 0
            while p < d1 {
                lx = mg_randlc(lx, a7)
                mg_v[base + p] = d2m46 * (lx as Float)
                p = p + 1
            }
            x1 = mg_randlc(x1, a1)
            i2 = i2 + 1
        }
        x0 = mg_randlc(x0, a2)
        i3 = i3 + 1
    }
    let mutable i = 0
    while i < 10 {
        mg_ten[i * 2 + 1] = 0.0
        mg_j1[i * 2 + 1] = 0
        mg_j2[i * 2 + 1] = 0
        mg_j3[i * 2 + 1] = 0
        mg_ten[i * 2 + 0] = 1.0
        mg_j1[i * 2 + 0] = 0
        mg_j2[i * 2 + 0] = 0
        mg_j3[i * 2 + 0] = 0
        i = i + 1
    }
    i3 = 2
    while i3 <= 33 {
        let mutable i2p = 2
        while i2p <= 33 {
            let mutable i1p = 2
            while i1p <= 33 {
                let o = (i1p - 1) + 34 * (i2p - 1) + 34 * 34 * (i3 - 1)
                let zv = mg_v[o]
                if zv > mg_ten[0 * 2 + 1] {
                    mg_ten[0 * 2 + 1] = zv
                    mg_j1[0 * 2 + 1] = i1p
                    mg_j2[0 * 2 + 1] = i2p
                    mg_j3[0 * 2 + 1] = i3
                    mg_bubble(1)
                }
                if zv < mg_ten[0 * 2 + 0] {
                    mg_ten[0 * 2 + 0] = zv
                    mg_j1[0 * 2 + 0] = i1p
                    mg_j2[0 * 2 + 0] = i2p
                    mg_j3[0 * 2 + 0] = i3
                    mg_bubble(0)
                }
                i1p = i1p + 1
            }
            i2p = i2p + 1
        }
        i3 = i3 + 1
    }
    let mutable i1x = 9
    let mutable i0x = 9
    let mutable ii = 9
    while ii >= 0 {
        if 0.0 < mg_ten[i1x * 2 + 1] {
            mg_jg0[ii * 2 + 1] = 0
            mg_jg1[ii * 2 + 1] = is1 - 2 + mg_j1[i1x * 2 + 1]
            mg_jg2[ii * 2 + 1] = is2 - 2 + mg_j2[i1x * 2 + 1]
            mg_jg3[ii * 2 + 1] = is3 - 2 + mg_j3[i1x * 2 + 1]
            i1x = i1x - 1
        } else {
            mg_jg0[ii * 2 + 1] = 0
            mg_jg1[ii * 2 + 1] = 0
            mg_jg2[ii * 2 + 1] = 0
            mg_jg3[ii * 2 + 1] = 0
        }
        if 1.0 > mg_ten[i0x * 2 + 0] {
            mg_jg0[ii * 2 + 0] = 0
            mg_jg1[ii * 2 + 0] = is1 - 2 + mg_j1[i0x * 2 + 0]
            mg_jg2[ii * 2 + 0] = is2 - 2 + mg_j2[i0x * 2 + 0]
            mg_jg3[ii * 2 + 0] = is3 - 2 + mg_j3[i0x * 2 + 0]
            i0x = i0x - 1
        } else {
            mg_jg0[ii * 2 + 0] = 0
            mg_jg1[ii * 2 + 0] = 0
            mg_jg2[ii * 2 + 0] = 0
            mg_jg3[ii * 2 + 0] = 0
        }
        ii = ii - 1
    }
    mg_zero3(mg_v, 0, 34, 34, 34)
    ii = 9
    while ii >= 0 {
        let o = (mg_jg1[ii * 2 + 0] - 1) + 34 * (mg_jg2[ii * 2 + 0] - 1) + 34 * 34 * (mg_jg3[ii * 2 + 0] - 1)
        mg_v[o] = 0.0 - 1.0
        ii = ii - 1
    }
    ii = 9
    while ii >= 0 {
        let o = (mg_jg1[ii * 2 + 1] - 1) + 34 * (mg_jg2[ii * 2 + 1] - 1) + 34 * 34 * (mg_jg3[ii * 2 + 1] - 1)
        mg_v[o] = 1.0
        ii = ii - 1
    }
    mg_comm3(mg_v, 0, 34, 34, 34)
}

function mg_mg3p() -> unit {
    let mutable k = 5
    while k >= 2 {
        mg_rprj3(k)
        k = k - 1
    }
    mg_zero3(mg_u, mg_ir[1], mg_m1[1], mg_m2[1], mg_m3[1])
    mg_psinv(1)
    k = 2
    while k <= 4 {
        mg_zero3(mg_u, mg_ir[k], mg_m1[k], mg_m2[k], mg_m3[k])
        mg_interp(mg_u, mg_ir[k - 1], k)
        mg_resid(mg_u, mg_r, mg_r, mg_ir[k], mg_ir[k], mg_ir[k], k)
        mg_psinv(k)
        k = k + 1
    }
    mg_interp(mg_u, mg_ir[4], 5)
    mg_resid(mg_u, mg_v, mg_r, mg_ir[5], 0, mg_ir[5], 5)
    mg_psinv(5)
}

function main() -> integer {
    let mutable d2m46 = 1.0
    let mutable e = 0
    while e < 46 {
        d2m46 = d2m46 * 0.5
        e = e + 1
    }
    mg_a[0] = (0.0 - 8.0) / 3.0
    mg_a[1] = 0.0
    mg_a[2] = 1.0 / 6.0
    mg_a[3] = 1.0 / 12.0
    mg_c[0] = (0.0 - 3.0) / 8.0
    mg_c[1] = 1.0 / 32.0
    mg_c[2] = (0.0 - 1.0) / 64.0
    mg_c[3] = 0.0
    mg_setup()
    mg_zero3(mg_u, 0, 34, 34, 34)
    mg_zran3(d2m46)
    println(" NAS Parallel Benchmarks (NPB3.3-SER) - MG Benchmark")
    println("")
    println(" No input file. Using compiled defaults")
    println(" Size:   32x  32x  32  (class S)")
    println(" Iterations:   4")
    println("")
    mg_resid(mg_u, mg_v, mg_r, 0, 0, 0, 5)
    mg_norm2u3(mg_r, 0, 34, 34, 34, 32768.0)
    // startup V-cycle
    mg_mg3p()
    mg_resid(mg_u, mg_v, mg_r, 0, 0, 0, 5)
    mg_setup()
    mg_zero3(mg_u, 0, 34, 34, 34)
    mg_zran3(d2m46)
    println(" Initialization time:           0.000 seconds")
    println("")
    mg_resid(mg_u, mg_v, mg_r, 0, 0, 0, 5)
    mg_norm2u3(mg_r, 0, 34, 34, 34, 32768.0)
    println("  iter   1")
    let mutable it = 1
    while it <= 4 {
        mg_mg3p()
        mg_resid(mg_u, mg_v, mg_r, 0, 0, 0, 5)
        it = it + 1
    }
    mg_norm2u3(mg_r, 0, 34, 34, 34, 32768.0)
    let rnm2 = mg_res[0]
    let err = fabs(rnm2 - 0.5307707005734e-4) / 0.5307707005734e-4
    println("")
    println(" Benchmark completed ")
    if err <= 1.0e-8 {
        println(" VERIFICATION SUCCESSFUL ")
        println(" L2 Norm is  " + format_float(rnm2, 17))
        println(" Error is    " + format_float(err, 17))
    } else {
        println(" VERIFICATION FAILED")
        println(" L2 Norm is             " + format_float(rnm2, 17))
        println(" The correct L2 Norm is " + format_float(0.5307707005734e-4, 17))
    }
    println("")
    if err <= 1.0e-8 {
        println(" Verification = SUCCESSFUL")
    } else {
        println(" Verification = UNSUCCESSFUL")
    }
    return 0
}
