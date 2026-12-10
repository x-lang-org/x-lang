// NAS Parallel Benchmarks 3.3 (serial) -- BT, class S.
// Port of NPB3.3-SER/BT (bt.f, initialize.f, exact_rhs.f, rhs.f,
// x_solve.f, y_solve.f, z_solve.f, solve_subs.f, add.f, error.f,
// exact_solution.f, set_constants.f, verify.f).
// 12x12x12 grid, 60 time steps, dt = 0.01.
//
// Flat-array layout follows Fortran column-major order:
//   u/rhs/forcing(m,i,j,k) at (m-1) + 5*i + 65*j + 845*k   (5x13x13x12)
//   us/vs/ws/qs/rho_i/square(i,j,k) at i + 13*j + 169*k    (13x13x12)
//   fjac/njac(m,n,pos) at (m-1) + 5*(n-1) + 25*pos         (5x5x13)
//   lhs(m,n,blk,pos) at (m-1) + 5*(n-1) + 25*(blk-1) + 75*pos
//       with blk aa=1, bb=2, cc=3                          (5x5x3x13)
//   ue/buf(pos,m) at pos + 13*(m-1); cuf/q(pos) at pos
//   ce(m,n) at (m-1)*13 + (n-1)

// ---------------- fields ----------------
let bt_u = array_filled_double(10140, 0.0)
let bt_rhs = array_filled_double(10140, 0.0)
let bt_forcing = array_filled_double(10140, 0.0)
let bt_us = array_filled_double(2028, 0.0)
let bt_vs = array_filled_double(2028, 0.0)
let bt_ws = array_filled_double(2028, 0.0)
let bt_qs = array_filled_double(2028, 0.0)
let bt_rho_i = array_filled_double(2028, 0.0)
let bt_square = array_filled_double(2028, 0.0)

// ---------------- block-tridiagonal work ----------------
let bt_lhs = array_filled_double(975, 0.0)
let bt_fjac = array_filled_double(325, 0.0)
let bt_njac = array_filled_double(325, 0.0)

// ---------------- 1-D work arrays ----------------
let bt_cuf = array_filled_double(13, 0.0)
let bt_q = array_filled_double(13, 0.0)
let bt_ue = array_filled_double(65, 0.0)
let bt_buf = array_filled_double(65, 0.0)

// ---------------- exact-solution coefficients ----------------
let bt_ce = array_filled_double(65, 0.0)
let bt_dtmp = array_filled_double(5, 0.0)
let bt_pface = array_filled_double(30, 0.0)

// ---------------- norms ----------------
let bt_xce = array_filled_double(5, 0.0)
let bt_xcr = array_filled_double(5, 0.0)
let bt_xceref = array_filled_double(5, 0.0)
let bt_xcrref = array_filled_double(5, 0.0)

// ---------------- constants ----------------
let bt_dt = 0.01
let bt_tx1 = 0.0
let bt_tx2 = 0.0
let bt_ty1 = 0.0
let bt_ty2 = 0.0
let bt_tz1 = 0.0
let bt_tz2 = 0.0
let bt_dx = array_filled_double(15, 0.0)
let bt_dssp = 0.0
let bt_dnxm1 = 0.0
let bt_dnym1 = 0.0
let bt_dnzm1 = 0.0
let bt_c1 = 0.0
let bt_c2 = 0.0
let bt_c3c4 = 0.0
let bt_c1345 = 0.0
let bt_con43 = 0.0
let bt_xxcon1 = 0.0
let bt_xxcon2 = 0.0
let bt_xxcon3 = 0.0
let bt_xxcon4 = 0.0
let bt_xxcon5 = 0.0
let bt_yycon1 = 0.0
let bt_yycon2 = 0.0
let bt_yycon3 = 0.0
let bt_yycon4 = 0.0
let bt_yycon5 = 0.0
let bt_zzcon1 = 0.0
let bt_zzcon2 = 0.0
let bt_zzcon3 = 0.0
let bt_zzcon4 = 0.0
let bt_zzcon5 = 0.0
let bt_dx1tx1 = 0.0
let bt_dx2tx1 = 0.0
let bt_dx3tx1 = 0.0
let bt_dx4tx1 = 0.0
let bt_dx5tx1 = 0.0
let bt_dy1ty1 = 0.0
let bt_dy2ty1 = 0.0
let bt_dy3ty1 = 0.0
let bt_dy4ty1 = 0.0
let bt_dy5ty1 = 0.0
let bt_dz1tz1 = 0.0
let bt_dz2tz1 = 0.0
let bt_dz3tz1 = 0.0
let bt_dz4tz1 = 0.0
let bt_dz5tz1 = 0.0

function bt_set_constants() -> unit {
    let c1 = 1.4
    let c2 = 0.4
    let c3 = 0.1
    let c4 = 1.0
    let c5 = 1.4
    bt_c1 = c1
    bt_c2 = c2

    bt_dnxm1 = 1.0 / 11.0
    bt_dnym1 = 1.0 / 11.0
    bt_dnzm1 = 1.0 / 11.0

    let c1c5 = c1 * c5
    let c3c4 = c3 * c4
    let c1345 = c1c5 * c3c4
    bt_c3c4 = c3c4
    bt_c1345 = c1345
    let conz1 = 1.0 - c1c5

    bt_tx1 = 1.0 / (bt_dnxm1 * bt_dnxm1)
    bt_tx2 = 1.0 / (2.0 * bt_dnxm1)
    let tx3 = 1.0 / bt_dnxm1
    bt_ty1 = 1.0 / (bt_dnym1 * bt_dnym1)
    bt_ty2 = 1.0 / (2.0 * bt_dnym1)
    let ty3 = 1.0 / bt_dnym1
    bt_tz1 = 1.0 / (bt_dnzm1 * bt_dnzm1)
    bt_tz2 = 1.0 / (2.0 * bt_dnzm1)
    let tz3 = 1.0 / bt_dnzm1

    let dx1 = 0.75
    let dx2 = 0.75
    let dx3 = 0.75
    let dx4 = 0.75
    let dx5 = 0.75
    let dy1 = 0.75
    let dy2 = 0.75
    let dy3 = 0.75
    let dy4 = 0.75
    let dy5 = 0.75
    let dz1 = 1.0
    let dz2 = 1.0
    let dz3 = 1.0
    let dz4 = 1.0
    let dz5 = 1.0

    bt_dx[0] = dx1
    bt_dx[1] = dx2
    bt_dx[2] = dx3
    bt_dx[3] = dx4
    bt_dx[4] = dx5
    bt_dx[5] = dy1
    bt_dx[6] = dy2
    bt_dx[7] = dy3
    bt_dx[8] = dy4
    bt_dx[9] = dy5
    bt_dx[10] = dz1
    bt_dx[11] = dz2
    bt_dx[12] = dz3
    bt_dx[13] = dz4
    bt_dx[14] = dz5

    let mutable mx = dy1
    if dz1 > mx { mx = dz1 }
    let mutable mx2 = dx1
    if mx > mx2 { mx2 = mx }
    bt_dssp = 0.25 * mx2

    let con43 = 4.0 / 3.0
    bt_con43 = con43
    let con16 = 1.0 / 6.0

    let c3c4tx3 = c3c4 * tx3
    let c3c4ty3 = c3c4 * ty3
    let c3c4tz3 = c3c4 * tz3

    bt_dx1tx1 = dx1 * bt_tx1
    bt_dx2tx1 = dx2 * bt_tx1
    bt_dx3tx1 = dx3 * bt_tx1
    bt_dx4tx1 = dx4 * bt_tx1
    bt_dx5tx1 = dx5 * bt_tx1
    bt_dy1ty1 = dy1 * bt_ty1
    bt_dy2ty1 = dy2 * bt_ty1
    bt_dy3ty1 = dy3 * bt_ty1
    bt_dy4ty1 = dy4 * bt_ty1
    bt_dy5ty1 = dy5 * bt_ty1
    bt_dz1tz1 = dz1 * bt_tz1
    bt_dz2tz1 = dz2 * bt_tz1
    bt_dz3tz1 = dz3 * bt_tz1
    bt_dz4tz1 = dz4 * bt_tz1
    bt_dz5tz1 = dz5 * bt_tz1

    bt_xxcon1 = c3c4tx3 * con43 * tx3
    bt_xxcon2 = c3c4tx3 * tx3
    bt_xxcon3 = c3c4tx3 * conz1 * tx3
    bt_xxcon4 = c3c4tx3 * con16 * tx3
    bt_xxcon5 = c3c4tx3 * c1c5 * tx3

    bt_yycon1 = c3c4ty3 * con43 * ty3
    bt_yycon2 = c3c4ty3 * ty3
    bt_yycon3 = c3c4ty3 * conz1 * ty3
    bt_yycon4 = c3c4ty3 * con16 * ty3
    bt_yycon5 = c3c4ty3 * c1c5 * ty3

    bt_zzcon1 = c3c4tz3 * con43 * tz3
    bt_zzcon2 = c3c4tz3 * tz3
    bt_zzcon3 = c3c4tz3 * conz1 * tz3
    bt_zzcon4 = c3c4tz3 * con16 * tz3
    bt_zzcon5 = c3c4tz3 * c1c5 * tz3

    // ce(m,n) at (m-1)*13 + (n-1)
    bt_ce[0] = 2.0
    bt_ce[1] = 0.0
    bt_ce[2] = 0.0
    bt_ce[3] = 4.0
    bt_ce[4] = 5.0
    bt_ce[5] = 3.0
    bt_ce[6] = 0.5
    bt_ce[7] = 0.02
    bt_ce[8] = 0.01
    bt_ce[9] = 0.03
    bt_ce[10] = 0.5
    bt_ce[11] = 0.4
    bt_ce[12] = 0.3

    bt_ce[13] = 1.0
    bt_ce[14] = 0.0
    bt_ce[15] = 0.0
    bt_ce[16] = 0.0
    bt_ce[17] = 1.0
    bt_ce[18] = 2.0
    bt_ce[19] = 3.0
    bt_ce[20] = 0.01
    bt_ce[21] = 0.03
    bt_ce[22] = 0.02
    bt_ce[23] = 0.4
    bt_ce[24] = 0.3
    bt_ce[25] = 0.5

    bt_ce[26] = 2.0
    bt_ce[27] = 2.0
    bt_ce[28] = 0.0
    bt_ce[29] = 0.0
    bt_ce[30] = 0.0
    bt_ce[31] = 2.0
    bt_ce[32] = 3.0
    bt_ce[33] = 0.04
    bt_ce[34] = 0.03
    bt_ce[35] = 0.05
    bt_ce[36] = 0.3
    bt_ce[37] = 0.5
    bt_ce[38] = 0.4

    bt_ce[39] = 2.0
    bt_ce[40] = 2.0
    bt_ce[41] = 0.0
    bt_ce[42] = 0.0
    bt_ce[43] = 0.0
    bt_ce[44] = 2.0
    bt_ce[45] = 3.0
    bt_ce[46] = 0.03
    bt_ce[47] = 0.05
    bt_ce[48] = 0.04
    bt_ce[49] = 0.2
    bt_ce[50] = 0.1
    bt_ce[51] = 0.3

    bt_ce[52] = 5.0
    bt_ce[53] = 4.0
    bt_ce[54] = 3.0
    bt_ce[55] = 2.0
    bt_ce[56] = 0.1
    bt_ce[57] = 0.4
    bt_ce[58] = 0.3
    bt_ce[59] = 0.05
    bt_ce[60] = 0.04
    bt_ce[61] = 0.03
    bt_ce[62] = 0.1
    bt_ce[63] = 0.3
    bt_ce[64] = 0.2
}

// Exact solution at (xi, eta, zeta); result in bt_dtmp[0..4].
function bt_exact_solution(xi: Float, eta: Float, zeta: Float) -> unit {
    let mutable m = 1
    while m <= 5 {
        let o = (m - 1) * 13
        bt_dtmp[m - 1] = bt_ce[o] +
            xi * (bt_ce[o + 1] + xi * (bt_ce[o + 4] +
            xi * (bt_ce[o + 7] + xi * bt_ce[o + 10]))) +
            eta * (bt_ce[o + 2] + eta * (bt_ce[o + 5] +
            eta * (bt_ce[o + 8] + eta * bt_ce[o + 11]))) +
            zeta * (bt_ce[o + 3] + zeta * (bt_ce[o + 6] +
            zeta * (bt_ce[o + 9] + zeta * bt_ce[o + 12])))
        m = m + 1
    }
}

function bt_initialize() -> unit {
    let mutable i = 0
    let mutable j = 0
    let mutable k = 0
    let mutable m = 1
    let mutable t = 0
    while t < 10140 {
        bt_u[t] = 1.0
        t = t + 1
    }

    // trilinear transfinite interpolation of the boundary values
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * bt_dnzm1
        j = 0
        while j <= 11 {
            let eta = (j as Float) * bt_dnym1
            i = 0
            while i <= 11 {
                let xi = (i as Float) * bt_dnxm1
                bt_exact_solution(0.0, eta, zeta)
                m = 1
                while m <= 5 {
                    bt_pface[(m - 1) + 0] = bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_exact_solution(1.0, eta, zeta)
                m = 1
                while m <= 5 {
                    bt_pface[(m - 1) + 15] = bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_exact_solution(xi, 0.0, zeta)
                m = 1
                while m <= 5 {
                    bt_pface[(m - 1) + 5] = bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_exact_solution(xi, 1.0, zeta)
                m = 1
                while m <= 5 {
                    bt_pface[(m - 1) + 20] = bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_exact_solution(xi, eta, 0.0)
                m = 1
                while m <= 5 {
                    bt_pface[(m - 1) + 10] = bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_exact_solution(xi, eta, 1.0)
                m = 1
                while m <= 5 {
                    bt_pface[(m - 1) + 25] = bt_dtmp[m - 1]
                    m = m + 1
                }
                let o = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let p11 = bt_pface[(m - 1) + 0]
                    let p12 = bt_pface[(m - 1) + 15]
                    let p21 = bt_pface[(m - 1) + 5]
                    let p22 = bt_pface[(m - 1) + 20]
                    let p31 = bt_pface[(m - 1) + 10]
                    let p32 = bt_pface[(m - 1) + 25]
                    let Pxi = xi * p12 + (1.0 - xi) * p11
                    let Peta = eta * p22 + (1.0 - eta) * p21
                    let Pzeta = zeta * p32 + (1.0 - zeta) * p31
                    bt_u[o + (m - 1)] = Pxi + Peta + Pzeta -
                        Pxi * Peta - Pxi * Pzeta - Peta * Pzeta +
                        Pxi * Peta * Pzeta
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // west face
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * bt_dnzm1
        j = 0
        while j <= 11 {
            let eta = (j as Float) * bt_dnym1
            bt_exact_solution(0.0, eta, zeta)
            let o = 0 + 65 * j + 845 * k
            m = 1
            while m <= 5 {
                bt_u[o + (m - 1)] = bt_dtmp[m - 1]
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // east face
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * bt_dnzm1
        j = 0
        while j <= 11 {
            let eta = (j as Float) * bt_dnym1
            bt_exact_solution(1.0, eta, zeta)
            let o = 5 * 11 + 65 * j + 845 * k
            m = 1
            while m <= 5 {
                bt_u[o + (m - 1)] = bt_dtmp[m - 1]
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // south face
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * bt_dnzm1
        i = 0
        while i <= 11 {
            let xi = (i as Float) * bt_dnxm1
            bt_exact_solution(xi, 0.0, zeta)
            let o = 5 * i + 0 + 845 * k
            m = 1
            while m <= 5 {
                bt_u[o + (m - 1)] = bt_dtmp[m - 1]
                m = m + 1
            }
            i = i + 1
        }
        k = k + 1
    }

    // north face
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * bt_dnzm1
        i = 0
        while i <= 11 {
            let xi = (i as Float) * bt_dnxm1
            bt_exact_solution(xi, 1.0, zeta)
            let o = 5 * i + 65 * 11 + 845 * k
            m = 1
            while m <= 5 {
                bt_u[o + (m - 1)] = bt_dtmp[m - 1]
                m = m + 1
            }
            i = i + 1
        }
        k = k + 1
    }

    // bottom face
    j = 0
    while j <= 11 {
        let eta = (j as Float) * bt_dnym1
        i = 0
        while i <= 11 {
            let xi = (i as Float) * bt_dnxm1
            bt_exact_solution(xi, eta, 0.0)
            let o = 5 * i + 65 * j + 0
            m = 1
            while m <= 5 {
                bt_u[o + (m - 1)] = bt_dtmp[m - 1]
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }

    // top face
    j = 0
    while j <= 11 {
        let eta = (j as Float) * bt_dnym1
        i = 0
        while i <= 11 {
            let xi = (i as Float) * bt_dnxm1
            bt_exact_solution(xi, eta, 1.0)
            let o = 5 * i + 65 * j + 845 * 11
            m = 1
            while m <= 5 {
                bt_u[o + (m - 1)] = bt_dtmp[m - 1]
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }
}

// ---------------------------------------------------------------------
// exact_rhs: right hand side based on the exact solution.
// ---------------------------------------------------------------------
function bt_exact_rhs() -> unit {
    let mutable i = 0
    let mutable j = 0
    let mutable k = 0
    let mutable m = 1
    let mutable t = 0
    while t < 10140 {
        bt_forcing[t] = 0.0
        t = t + 1
    }

    // xi-direction flux differences
    k = 1
    while k <= 10 {
        let zeta = (k as Float) * bt_dnzm1
        j = 1
        while j <= 10 {
            let eta = (j as Float) * bt_dnym1

            i = 0
            while i <= 11 {
                let xi = (i as Float) * bt_dnxm1
                bt_exact_solution(xi, eta, zeta)
                m = 1
                while m <= 5 {
                    bt_ue[i + 13 * (m - 1)] = bt_dtmp[m - 1]
                    m = m + 1
                }
                let dtpp = 1.0 / bt_dtmp[0]
                m = 2
                while m <= 5 {
                    bt_buf[i + 13 * (m - 1)] = dtpp * bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_cuf[i] = bt_buf[i + 13] * bt_buf[i + 13]
                bt_buf[i] = bt_cuf[i] + bt_buf[i + 26] * bt_buf[i + 26] +
                    bt_buf[i + 39] * bt_buf[i + 39]
                bt_q[i] = 0.5 * (bt_buf[i + 13] * bt_ue[i + 13] +
                    bt_buf[i + 26] * bt_ue[i + 26] +
                    bt_buf[i + 39] * bt_ue[i + 39])
                i = i + 1
            }

            i = 1
            while i <= 10 {
                let im1 = i - 1
                let ip1 = i + 1
                let fo = 5 * i + 65 * j + 845 * k

                bt_forcing[fo] = bt_forcing[fo] -
                    bt_tx2 * (bt_ue[ip1 + 13] - bt_ue[im1 + 13]) +
                    bt_dx1tx1 * (bt_ue[ip1] - 2.0 * bt_ue[i] + bt_ue[im1])

                bt_forcing[fo + 1] = bt_forcing[fo + 1] - bt_tx2 * (
                    (bt_ue[ip1 + 13] * bt_buf[ip1 + 13] +
                    bt_c2 * (bt_ue[ip1 + 52] - bt_q[ip1])) -
                    (bt_ue[im1 + 13] * bt_buf[im1 + 13] +
                    bt_c2 * (bt_ue[im1 + 52] - bt_q[im1]))) +
                    bt_xxcon1 * (bt_buf[ip1 + 13] - 2.0 * bt_buf[i + 13] +
                    bt_buf[im1 + 13]) +
                    bt_dx2tx1 * (bt_ue[ip1 + 13] - 2.0 * bt_ue[i + 13] +
                    bt_ue[im1 + 13])

                bt_forcing[fo + 2] = bt_forcing[fo + 2] - bt_tx2 * (
                    bt_ue[ip1 + 26] * bt_buf[ip1 + 13] -
                    bt_ue[im1 + 26] * bt_buf[im1 + 13]) +
                    bt_xxcon2 * (bt_buf[ip1 + 26] - 2.0 * bt_buf[i + 26] +
                    bt_buf[im1 + 26]) +
                    bt_dx3tx1 * (bt_ue[ip1 + 26] - 2.0 * bt_ue[i + 26] +
                    bt_ue[im1 + 26])

                bt_forcing[fo + 3] = bt_forcing[fo + 3] - bt_tx2 * (
                    bt_ue[ip1 + 39] * bt_buf[ip1 + 13] -
                    bt_ue[im1 + 39] * bt_buf[im1 + 13]) +
                    bt_xxcon2 * (bt_buf[ip1 + 39] - 2.0 * bt_buf[i + 39] +
                    bt_buf[im1 + 39]) +
                    bt_dx4tx1 * (bt_ue[ip1 + 39] - 2.0 * bt_ue[i + 39] +
                    bt_ue[im1 + 39])

                bt_forcing[fo + 4] = bt_forcing[fo + 4] - bt_tx2 * (
                    bt_buf[ip1 + 13] * (bt_c1 * bt_ue[ip1 + 52] -
                    bt_c2 * bt_q[ip1]) -
                    bt_buf[im1 + 13] * (bt_c1 * bt_ue[im1 + 52] -
                    bt_c2 * bt_q[im1])) +
                    0.5 * bt_xxcon3 * (bt_buf[ip1] - 2.0 * bt_buf[i] +
                    bt_buf[im1]) +
                    bt_xxcon4 * (bt_cuf[ip1] - 2.0 * bt_cuf[i] +
                    bt_cuf[im1]) +
                    bt_xxcon5 * (bt_buf[ip1 + 52] - 2.0 * bt_buf[i + 52] +
                    bt_buf[im1 + 52]) +
                    bt_dx5tx1 * (bt_ue[ip1 + 52] - 2.0 * bt_ue[i + 52] +
                    bt_ue[im1 + 52])
                i = i + 1
            }

            // fourth-order dissipation
            m = 1
            while m <= 5 {
                let mm = 13 * (m - 1)
                let f1 = 5 * 1 + 65 * j + 845 * k
                bt_forcing[f1 + (m - 1)] = bt_forcing[f1 + (m - 1)] -
                    bt_dssp * (5.0 * bt_ue[1 + mm] - 4.0 * bt_ue[2 + mm] +
                    bt_ue[3 + mm])
                let f2 = 5 * 2 + 65 * j + 845 * k
                bt_forcing[f2 + (m - 1)] = bt_forcing[f2 + (m - 1)] -
                    bt_dssp * (-4.0 * bt_ue[1 + mm] + 6.0 * bt_ue[2 + mm] -
                    4.0 * bt_ue[3 + mm] + bt_ue[4 + mm])
                m = m + 1
            }

            i = 3
            while i <= 8 {
                let fo = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let mm = 13 * (m - 1)
                    bt_forcing[fo + (m - 1)] = bt_forcing[fo + (m - 1)] -
                        bt_dssp * (bt_ue[i - 2 + mm] - 4.0 * bt_ue[i - 1 + mm] +
                        6.0 * bt_ue[i + mm] - 4.0 * bt_ue[i + 1 + mm] +
                        bt_ue[i + 2 + mm])
                    m = m + 1
                }
                i = i + 1
            }

            m = 1
            while m <= 5 {
                let mm = 13 * (m - 1)
                let f9 = 5 * 9 + 65 * j + 845 * k
                bt_forcing[f9 + (m - 1)] = bt_forcing[f9 + (m - 1)] -
                    bt_dssp * (bt_ue[9 - 2 + mm] - 4.0 * bt_ue[9 - 1 + mm] +
                    6.0 * bt_ue[9 + mm] - 4.0 * bt_ue[9 + 1 + mm])
                let f10 = 5 * 10 + 65 * j + 845 * k
                bt_forcing[f10 + (m - 1)] = bt_forcing[f10 + (m - 1)] -
                    bt_dssp * (bt_ue[10 - 2 + mm] - 4.0 * bt_ue[10 - 1 + mm] +
                    5.0 * bt_ue[10 + mm])
                m = m + 1
            }

            j = j + 1
        }
        k = k + 1
    }

    // eta-direction flux differences
    k = 1
    while k <= 10 {
        let zeta = (k as Float) * bt_dnzm1
        i = 1
        while i <= 10 {
            let xi = (i as Float) * bt_dnxm1

            j = 0
            while j <= 11 {
                let eta = (j as Float) * bt_dnym1
                bt_exact_solution(xi, eta, zeta)
                m = 1
                while m <= 5 {
                    bt_ue[j + 13 * (m - 1)] = bt_dtmp[m - 1]
                    m = m + 1
                }
                let dtpp = 1.0 / bt_dtmp[0]
                m = 2
                while m <= 5 {
                    bt_buf[j + 13 * (m - 1)] = dtpp * bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_cuf[j] = bt_buf[j + 26] * bt_buf[j + 26]
                bt_buf[j] = bt_cuf[j] + bt_buf[j + 13] * bt_buf[j + 13] +
                    bt_buf[j + 39] * bt_buf[j + 39]
                bt_q[j] = 0.5 * (bt_buf[j + 13] * bt_ue[j + 13] +
                    bt_buf[j + 26] * bt_ue[j + 26] +
                    bt_buf[j + 39] * bt_ue[j + 39])
                j = j + 1
            }

            j = 1
            while j <= 10 {
                let jm1 = j - 1
                let jp1 = j + 1
                let fo = 5 * i + 65 * j + 845 * k

                bt_forcing[fo] = bt_forcing[fo] -
                    bt_ty2 * (bt_ue[jp1 + 26] - bt_ue[jm1 + 26]) +
                    bt_dy1ty1 * (bt_ue[jp1] - 2.0 * bt_ue[j] + bt_ue[jm1])

                bt_forcing[fo + 1] = bt_forcing[fo + 1] - bt_ty2 * (
                    bt_ue[jp1 + 13] * bt_buf[jp1 + 26] -
                    bt_ue[jm1 + 13] * bt_buf[jm1 + 26]) +
                    bt_yycon2 * (bt_buf[jp1 + 13] - 2.0 * bt_buf[j + 13] +
                    bt_buf[jm1 + 13]) +
                    bt_dy2ty1 * (bt_ue[jp1 + 13] - 2.0 * bt_ue[j + 13] +
                    bt_ue[jm1 + 13])

                bt_forcing[fo + 2] = bt_forcing[fo + 2] - bt_ty2 * (
                    (bt_ue[jp1 + 26] * bt_buf[jp1 + 26] +
                    bt_c2 * (bt_ue[jp1 + 52] - bt_q[jp1])) -
                    (bt_ue[jm1 + 26] * bt_buf[jm1 + 26] +
                    bt_c2 * (bt_ue[jm1 + 52] - bt_q[jm1]))) +
                    bt_yycon1 * (bt_buf[jp1 + 26] - 2.0 * bt_buf[j + 26] +
                    bt_buf[jm1 + 26]) +
                    bt_dy3ty1 * (bt_ue[jp1 + 26] - 2.0 * bt_ue[j + 26] +
                    bt_ue[jm1 + 26])

                bt_forcing[fo + 3] = bt_forcing[fo + 3] - bt_ty2 * (
                    bt_ue[jp1 + 39] * bt_buf[jp1 + 26] -
                    bt_ue[jm1 + 39] * bt_buf[jm1 + 26]) +
                    bt_yycon2 * (bt_buf[jp1 + 39] - 2.0 * bt_buf[j + 39] +
                    bt_buf[jm1 + 39]) +
                    bt_dy4ty1 * (bt_ue[jp1 + 39] - 2.0 * bt_ue[j + 39] +
                    bt_ue[jm1 + 39])

                bt_forcing[fo + 4] = bt_forcing[fo + 4] - bt_ty2 * (
                    bt_buf[jp1 + 26] * (bt_c1 * bt_ue[jp1 + 52] -
                    bt_c2 * bt_q[jp1]) -
                    bt_buf[jm1 + 26] * (bt_c1 * bt_ue[jm1 + 52] -
                    bt_c2 * bt_q[jm1])) +
                    0.5 * bt_yycon3 * (bt_buf[jp1] - 2.0 * bt_buf[j] +
                    bt_buf[jm1]) +
                    bt_yycon4 * (bt_cuf[jp1] - 2.0 * bt_cuf[j] +
                    bt_cuf[jm1]) +
                    bt_yycon5 * (bt_buf[jp1 + 52] - 2.0 * bt_buf[j + 52] +
                    bt_buf[jm1 + 52]) +
                    bt_dy5ty1 * (bt_ue[jp1 + 52] - 2.0 * bt_ue[j + 52] +
                    bt_ue[jm1 + 52])
                j = j + 1
            }

            // fourth-order dissipation
            m = 1
            while m <= 5 {
                let mm = 13 * (m - 1)
                let f1 = 5 * i + 65 * 1 + 845 * k
                bt_forcing[f1 + (m - 1)] = bt_forcing[f1 + (m - 1)] -
                    bt_dssp * (5.0 * bt_ue[1 + mm] - 4.0 * bt_ue[2 + mm] +
                    bt_ue[3 + mm])
                let f2 = 5 * i + 65 * 2 + 845 * k
                bt_forcing[f2 + (m - 1)] = bt_forcing[f2 + (m - 1)] -
                    bt_dssp * (-4.0 * bt_ue[1 + mm] + 6.0 * bt_ue[2 + mm] -
                    4.0 * bt_ue[3 + mm] + bt_ue[4 + mm])
                m = m + 1
            }

            j = 3
            while j <= 8 {
                let fo = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let mm = 13 * (m - 1)
                    bt_forcing[fo + (m - 1)] = bt_forcing[fo + (m - 1)] -
                        bt_dssp * (bt_ue[j - 2 + mm] - 4.0 * bt_ue[j - 1 + mm] +
                        6.0 * bt_ue[j + mm] - 4.0 * bt_ue[j + 1 + mm] +
                        bt_ue[j + 2 + mm])
                    m = m + 1
                }
                j = j + 1
            }

            m = 1
            while m <= 5 {
                let mm = 13 * (m - 1)
                let f9 = 5 * i + 65 * 9 + 845 * k
                bt_forcing[f9 + (m - 1)] = bt_forcing[f9 + (m - 1)] -
                    bt_dssp * (bt_ue[9 - 2 + mm] - 4.0 * bt_ue[9 - 1 + mm] +
                    6.0 * bt_ue[9 + mm] - 4.0 * bt_ue[9 + 1 + mm])
                let f10 = 5 * i + 65 * 10 + 845 * k
                bt_forcing[f10 + (m - 1)] = bt_forcing[f10 + (m - 1)] -
                    bt_dssp * (bt_ue[10 - 2 + mm] - 4.0 * bt_ue[10 - 1 + mm] +
                    5.0 * bt_ue[10 + mm])
                m = m + 1
            }

            i = i + 1
        }
        k = k + 1
    }

    // zeta-direction flux differences
    j = 1
    while j <= 10 {
        let eta = (j as Float) * bt_dnym1
        i = 1
        while i <= 10 {
            let xi = (i as Float) * bt_dnxm1

            k = 0
            while k <= 11 {
                let zeta = (k as Float) * bt_dnzm1
                bt_exact_solution(xi, eta, zeta)
                m = 1
                while m <= 5 {
                    bt_ue[k + 13 * (m - 1)] = bt_dtmp[m - 1]
                    m = m + 1
                }
                let dtpp = 1.0 / bt_dtmp[0]
                m = 2
                while m <= 5 {
                    bt_buf[k + 13 * (m - 1)] = dtpp * bt_dtmp[m - 1]
                    m = m + 1
                }
                bt_cuf[k] = bt_buf[k + 39] * bt_buf[k + 39]
                bt_buf[k] = bt_cuf[k] + bt_buf[k + 13] * bt_buf[k + 13] +
                    bt_buf[k + 26] * bt_buf[k + 26]
                bt_q[k] = 0.5 * (bt_buf[k + 13] * bt_ue[k + 13] +
                    bt_buf[k + 26] * bt_ue[k + 26] +
                    bt_buf[k + 39] * bt_ue[k + 39])
                k = k + 1
            }

            k = 1
            while k <= 10 {
                let km1 = k - 1
                let kp1 = k + 1
                let fo = 5 * i + 65 * j + 845 * k

                bt_forcing[fo] = bt_forcing[fo] -
                    bt_tz2 * (bt_ue[kp1 + 39] - bt_ue[km1 + 39]) +
                    bt_dz1tz1 * (bt_ue[kp1] - 2.0 * bt_ue[k] + bt_ue[km1])

                bt_forcing[fo + 1] = bt_forcing[fo + 1] - bt_tz2 * (
                    bt_ue[kp1 + 13] * bt_buf[kp1 + 39] -
                    bt_ue[km1 + 13] * bt_buf[km1 + 39]) +
                    bt_zzcon2 * (bt_buf[kp1 + 13] - 2.0 * bt_buf[k + 13] +
                    bt_buf[km1 + 13]) +
                    bt_dz2tz1 * (bt_ue[kp1 + 13] - 2.0 * bt_ue[k + 13] +
                    bt_ue[km1 + 13])

                bt_forcing[fo + 2] = bt_forcing[fo + 2] - bt_tz2 * (
                    bt_ue[kp1 + 26] * bt_buf[kp1 + 39] -
                    bt_ue[km1 + 26] * bt_buf[km1 + 39]) +
                    bt_zzcon2 * (bt_buf[kp1 + 26] - 2.0 * bt_buf[k + 26] +
                    bt_buf[km1 + 26]) +
                    bt_dz3tz1 * (bt_ue[kp1 + 26] - 2.0 * bt_ue[k + 26] +
                    bt_ue[km1 + 26])

                bt_forcing[fo + 3] = bt_forcing[fo + 3] - bt_tz2 * (
                    (bt_ue[kp1 + 39] * bt_buf[kp1 + 39] +
                    bt_c2 * (bt_ue[kp1 + 52] - bt_q[kp1])) -
                    (bt_ue[km1 + 39] * bt_buf[km1 + 39] +
                    bt_c2 * (bt_ue[km1 + 52] - bt_q[km1]))) +
                    bt_zzcon1 * (bt_buf[kp1 + 39] - 2.0 * bt_buf[k + 39] +
                    bt_buf[km1 + 39]) +
                    bt_dz4tz1 * (bt_ue[kp1 + 39] - 2.0 * bt_ue[k + 39] +
                    bt_ue[km1 + 39])

                bt_forcing[fo + 4] = bt_forcing[fo + 4] - bt_tz2 * (
                    bt_buf[kp1 + 39] * (bt_c1 * bt_ue[kp1 + 52] -
                    bt_c2 * bt_q[kp1]) -
                    bt_buf[km1 + 39] * (bt_c1 * bt_ue[km1 + 52] -
                    bt_c2 * bt_q[km1])) +
                    0.5 * bt_zzcon3 * (bt_buf[kp1] - 2.0 * bt_buf[k] +
                    bt_buf[km1]) +
                    bt_zzcon4 * (bt_cuf[kp1] - 2.0 * bt_cuf[k] +
                    bt_cuf[km1]) +
                    bt_zzcon5 * (bt_buf[kp1 + 52] - 2.0 * bt_buf[k + 52] +
                    bt_buf[km1 + 52]) +
                    bt_dz5tz1 * (bt_ue[kp1 + 52] - 2.0 * bt_ue[k + 52] +
                    bt_ue[km1 + 52])
                k = k + 1
            }

            // fourth-order dissipation
            m = 1
            while m <= 5 {
                let mm = 13 * (m - 1)
                let f1 = 5 * i + 65 * j + 845 * 1
                bt_forcing[f1 + (m - 1)] = bt_forcing[f1 + (m - 1)] -
                    bt_dssp * (5.0 * bt_ue[1 + mm] - 4.0 * bt_ue[2 + mm] +
                    bt_ue[3 + mm])
                let f2 = 5 * i + 65 * j + 845 * 2
                bt_forcing[f2 + (m - 1)] = bt_forcing[f2 + (m - 1)] -
                    bt_dssp * (-4.0 * bt_ue[1 + mm] + 6.0 * bt_ue[2 + mm] -
                    4.0 * bt_ue[3 + mm] + bt_ue[4 + mm])
                m = m + 1
            }

            k = 3
            while k <= 8 {
                let fo = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let mm = 13 * (m - 1)
                    bt_forcing[fo + (m - 1)] = bt_forcing[fo + (m - 1)] -
                        bt_dssp * (bt_ue[k - 2 + mm] - 4.0 * bt_ue[k - 1 + mm] +
                        6.0 * bt_ue[k + mm] - 4.0 * bt_ue[k + 1 + mm] +
                        bt_ue[k + 2 + mm])
                    m = m + 1
                }
                k = k + 1
            }

            m = 1
            while m <= 5 {
                let mm = 13 * (m - 1)
                let f9 = 5 * i + 65 * j + 845 * 9
                bt_forcing[f9 + (m - 1)] = bt_forcing[f9 + (m - 1)] -
                    bt_dssp * (bt_ue[9 - 2 + mm] - 4.0 * bt_ue[9 - 1 + mm] +
                    6.0 * bt_ue[9 + mm] - 4.0 * bt_ue[9 + 1 + mm])
                let f10 = 5 * i + 65 * j + 845 * 10
                bt_forcing[f10 + (m - 1)] = bt_forcing[f10 + (m - 1)] -
                    bt_dssp * (bt_ue[10 - 2 + mm] - 4.0 * bt_ue[10 - 1 + mm] +
                    5.0 * bt_ue[10 + mm])
                m = m + 1
            }

            i = i + 1
        }
        j = j + 1
    }

    // change the sign of the forcing function
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let fo = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    bt_forcing[fo + (m - 1)] = -1.0 * bt_forcing[fo + (m - 1)]
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

// ---------------------------------------------------------------------
// compute_rhs: right hand side from the current field.
// ---------------------------------------------------------------------
function bt_compute_rhs() -> unit {
    let mutable i = 0
    let mutable j = 0
    let mutable k = 0
    let mutable m = 1
    let mutable t = 0

    // reciprocal density, kinetic energy, speed of sound
    k = 0
    while k <= 11 {
        j = 0
        while j <= 11 {
            i = 0
            while i <= 11 {
                let o = i + 13 * j + 169 * k
                let ub = 5 * i + 65 * j + 845 * k
                let rho_inv = 1.0 / bt_u[ub]
                bt_rho_i[o] = rho_inv
                bt_us[o] = bt_u[ub + 1] * rho_inv
                bt_vs[o] = bt_u[ub + 2] * rho_inv
                bt_ws[o] = bt_u[ub + 3] * rho_inv
                bt_square[o] = 0.5 * (bt_u[ub + 1] * bt_u[ub + 1] +
                    bt_u[ub + 2] * bt_u[ub + 2] +
                    bt_u[ub + 3] * bt_u[ub + 3]) * rho_inv
                bt_qs[o] = bt_square[o] * rho_inv
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // copy the exact forcing term to the right hand side
    t = 0
    while t < 10140 {
        bt_rhs[t] = bt_forcing[t]
        t = t + 1
    }

    // xi-direction fluxes
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let so = 13 * j + 169 * k
                let ub = 5 * i + 65 * j + 845 * k
                let uijk = bt_us[i + so]
                let up1 = bt_us[i + 1 + so]
                let um1 = bt_us[i - 1 + so]

                bt_rhs[ub] = bt_rhs[ub] + bt_dx1tx1 *
                    (bt_u[ub + 5] - 2.0 * bt_u[ub] + bt_u[ub - 5]) -
                    bt_tx2 * (bt_u[ub + 6] - bt_u[ub - 4])

                bt_rhs[ub + 1] = bt_rhs[ub + 1] + bt_dx2tx1 *
                    (bt_u[ub + 6] - 2.0 * bt_u[ub + 1] + bt_u[ub - 4]) +
                    (bt_xxcon2 * bt_con43) * (up1 - 2.0 * uijk + um1) -
                    bt_tx2 * (bt_u[ub + 6] * up1 - bt_u[ub - 4] * um1 +
                    (bt_u[ub + 9] - bt_square[i + 1 + so] -
                    bt_u[ub - 1] + bt_square[i - 1 + so]) * bt_c2)

                bt_rhs[ub + 2] = bt_rhs[ub + 2] + bt_dx3tx1 *
                    (bt_u[ub + 7] - 2.0 * bt_u[ub + 2] + bt_u[ub - 3]) +
                    bt_xxcon2 * (bt_vs[i + 1 + so] - 2.0 * bt_vs[i + so] +
                    bt_vs[i - 1 + so]) -
                    bt_tx2 * (bt_u[ub + 7] * up1 - bt_u[ub - 3] * um1)

                bt_rhs[ub + 3] = bt_rhs[ub + 3] + bt_dx4tx1 *
                    (bt_u[ub + 8] - 2.0 * bt_u[ub + 3] + bt_u[ub - 2]) +
                    bt_xxcon2 * (bt_ws[i + 1 + so] - 2.0 * bt_ws[i + so] +
                    bt_ws[i - 1 + so]) -
                    bt_tx2 * (bt_u[ub + 8] * up1 - bt_u[ub - 2] * um1)

                bt_rhs[ub + 4] = bt_rhs[ub + 4] + bt_dx5tx1 *
                    (bt_u[ub + 9] - 2.0 * bt_u[ub + 4] + bt_u[ub - 1]) +
                    bt_xxcon3 * (bt_qs[i + 1 + so] - 2.0 * bt_qs[i + so] +
                    bt_qs[i - 1 + so]) +
                    bt_xxcon4 * (up1 * up1 - 2.0 * uijk * uijk +
                    um1 * um1) +
                    bt_xxcon5 * (bt_u[ub + 9] * bt_rho_i[i + 1 + so] -
                    2.0 * bt_u[ub + 4] * bt_rho_i[i + so] +
                    bt_u[ub - 1] * bt_rho_i[i - 1 + so]) -
                    bt_tx2 * ((bt_c1 * bt_u[ub + 9] -
                    bt_c2 * bt_square[i + 1 + so]) * up1 -
                    (bt_c1 * bt_u[ub - 1] -
                    bt_c2 * bt_square[i - 1 + so]) * um1)
                i = i + 1
            }

            // fourth-order xi-direction dissipation
            j = j + 0
            let jb = 65 * j + 845 * k
            m = 1
            while m <= 5 {
                let f1 = 5 * 1 + jb
                bt_rhs[f1 + (m - 1)] = bt_rhs[f1 + (m - 1)] - bt_dssp *
                    (5.0 * bt_u[f1 + (m - 1)] - 4.0 * bt_u[5 * 2 + jb + (m - 1)] +
                    bt_u[5 * 3 + jb + (m - 1)])
                let f2 = 5 * 2 + jb
                bt_rhs[f2 + (m - 1)] = bt_rhs[f2 + (m - 1)] - bt_dssp *
                    (-4.0 * bt_u[5 * 1 + jb + (m - 1)] + 6.0 * bt_u[f2 + (m - 1)] -
                    4.0 * bt_u[5 * 3 + jb + (m - 1)] + bt_u[5 * 4 + jb + (m - 1)])
                m = m + 1
            }

            i = 3
            while i <= 8 {
                let o = 5 * i + jb
                m = 1
                while m <= 5 {
                    bt_rhs[o + (m - 1)] = bt_rhs[o + (m - 1)] - bt_dssp *
                        (bt_u[5 * (i - 2) + jb + (m - 1)] -
                        4.0 * bt_u[5 * (i - 1) + jb + (m - 1)] +
                        6.0 * bt_u[o + (m - 1)] -
                        4.0 * bt_u[5 * (i + 1) + jb + (m - 1)] +
                        bt_u[5 * (i + 2) + jb + (m - 1)])
                    m = m + 1
                }
                i = i + 1
            }

            m = 1
            while m <= 5 {
                let f9 = 5 * 9 + jb
                bt_rhs[f9 + (m - 1)] = bt_rhs[f9 + (m - 1)] - bt_dssp *
                    (bt_u[5 * 7 + jb + (m - 1)] - 4.0 * bt_u[5 * 8 + jb + (m - 1)] +
                    6.0 * bt_u[f9 + (m - 1)] - 4.0 * bt_u[5 * 10 + jb + (m - 1)])
                let f10 = 5 * 10 + jb
                bt_rhs[f10 + (m - 1)] = bt_rhs[f10 + (m - 1)] - bt_dssp *
                    (bt_u[5 * 8 + jb + (m - 1)] - 4.0 * bt_u[5 * 9 + jb + (m - 1)] +
                    5.0 * bt_u[f10 + (m - 1)])
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // eta-direction fluxes
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let so = i + 13 * j + 169 * k
                let ub = 5 * i + 65 * j + 845 * k
                let vijk = bt_vs[so]
                let vp1 = bt_vs[so + 13]
                let vm1 = bt_vs[so - 13]

                bt_rhs[ub] = bt_rhs[ub] + bt_dy1ty1 *
                    (bt_u[ub + 65] - 2.0 * bt_u[ub] + bt_u[ub - 65]) -
                    bt_ty2 * (bt_u[ub + 67] - bt_u[ub - 63])

                bt_rhs[ub + 1] = bt_rhs[ub + 1] + bt_dy2ty1 *
                    (bt_u[ub + 66] - 2.0 * bt_u[ub + 1] + bt_u[ub - 64]) +
                    bt_yycon2 * (bt_us[so + 13] - 2.0 * bt_us[so] +
                    bt_us[so - 13]) -
                    bt_ty2 * (bt_u[ub + 66] * vp1 - bt_u[ub - 64] * vm1)

                bt_rhs[ub + 2] = bt_rhs[ub + 2] + bt_dy3ty1 *
                    (bt_u[ub + 67] - 2.0 * bt_u[ub + 2] + bt_u[ub - 63]) +
                    (bt_yycon2 * bt_con43) * (vp1 - 2.0 * vijk + vm1) -
                    bt_ty2 * (bt_u[ub + 67] * vp1 - bt_u[ub - 63] * vm1 +
                    (bt_u[ub + 69] - bt_square[so + 13] -
                    bt_u[ub - 61] + bt_square[so - 13]) * bt_c2)

                bt_rhs[ub + 3] = bt_rhs[ub + 3] + bt_dy4ty1 *
                    (bt_u[ub + 68] - 2.0 * bt_u[ub + 3] + bt_u[ub - 62]) +
                    bt_yycon2 * (bt_ws[so + 13] - 2.0 * bt_ws[so] +
                    bt_ws[so - 13]) -
                    bt_ty2 * (bt_u[ub + 68] * vp1 - bt_u[ub - 62] * vm1)

                bt_rhs[ub + 4] = bt_rhs[ub + 4] + bt_dy5ty1 *
                    (bt_u[ub + 69] - 2.0 * bt_u[ub + 4] + bt_u[ub - 61]) +
                    bt_yycon3 * (bt_qs[so + 13] - 2.0 * bt_qs[so] +
                    bt_qs[so - 13]) +
                    bt_yycon4 * (vp1 * vp1 - 2.0 * vijk * vijk +
                    vm1 * vm1) +
                    bt_yycon5 * (bt_u[ub + 69] * bt_rho_i[so + 13] -
                    2.0 * bt_u[ub + 4] * bt_rho_i[so] +
                    bt_u[ub - 61] * bt_rho_i[so - 13]) -
                    bt_ty2 * ((bt_c1 * bt_u[ub + 69] -
                    bt_c2 * bt_square[so + 13]) * vp1 -
                    (bt_c1 * bt_u[ub - 61] -
                    bt_c2 * bt_square[so - 13]) * vm1)
                i = i + 1
            }
            j = j + 1
        }

        // fourth-order eta-direction dissipation
        j = 1
        while j <= 2 {
            let jb = 65 * j + 845 * k
            i = 1
            while i <= 10 {
                let o = 5 * i + jb
                m = 1
                while m <= 5 {
                    let mutval = 0.0
                    if j == 1 {
                        mutval = 5.0 * bt_u[o + (m - 1)] -
                            4.0 * bt_u[5 * i + 65 * 2 + 845 * k + (m - 1)] +
                            bt_u[5 * i + 65 * 3 + 845 * k + (m - 1)]
                    } else {
                        mutval = -4.0 * bt_u[5 * i + 65 * 1 + 845 * k + (m - 1)] +
                            6.0 * bt_u[o + (m - 1)] -
                            4.0 * bt_u[5 * i + 65 * 3 + 845 * k + (m - 1)] +
                            bt_u[5 * i + 65 * 4 + 845 * k + (m - 1)]
                    }
                    bt_rhs[o + (m - 1)] = bt_rhs[o + (m - 1)] - bt_dssp * mutval
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }

        j = 3
        while j <= 8 {
            let jb = 65 * j + 845 * k
            i = 1
            while i <= 10 {
                let o = 5 * i + jb
                m = 1
                while m <= 5 {
                    bt_rhs[o + (m - 1)] = bt_rhs[o + (m - 1)] - bt_dssp *
                        (bt_u[5 * i + 65 * (j - 2) + 845 * k + (m - 1)] -
                        4.0 * bt_u[5 * i + 65 * (j - 1) + 845 * k + (m - 1)] +
                        6.0 * bt_u[o + (m - 1)] -
                        4.0 * bt_u[5 * i + 65 * (j + 1) + 845 * k + (m - 1)] +
                        bt_u[5 * i + 65 * (j + 2) + 845 * k + (m - 1)])
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }

        j = 9
        while j <= 10 {
            let jb = 65 * j + 845 * k
            i = 1
            while i <= 10 {
                let o = 5 * i + jb
                m = 1
                while m <= 5 {
                    let mutval = 0.0
                    if j == 9 {
                        mutval = bt_u[5 * i + 65 * 7 + 845 * k + (m - 1)] -
                            4.0 * bt_u[5 * i + 65 * 8 + 845 * k + (m - 1)] +
                            6.0 * bt_u[o + (m - 1)] -
                            4.0 * bt_u[5 * i + 65 * 10 + 845 * k + (m - 1)]
                    } else {
                        mutval = bt_u[5 * i + 65 * 8 + 845 * k + (m - 1)] -
                            4.0 * bt_u[5 * i + 65 * 9 + 845 * k + (m - 1)] +
                            5.0 * bt_u[o + (m - 1)]
                    }
                    bt_rhs[o + (m - 1)] = bt_rhs[o + (m - 1)] - bt_dssp * mutval
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // zeta-direction fluxes
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let so = i + 13 * j + 169 * k
                let ub = 5 * i + 65 * j + 845 * k
                let wijk = bt_ws[so]
                let wp1 = bt_ws[so + 169]
                let wm1 = bt_ws[so - 169]

                bt_rhs[ub] = bt_rhs[ub] + bt_dz1tz1 *
                    (bt_u[ub + 845] - 2.0 * bt_u[ub] + bt_u[ub - 845]) -
                    bt_tz2 * (bt_u[ub + 848] - bt_u[ub - 842])

                bt_rhs[ub + 1] = bt_rhs[ub + 1] + bt_dz2tz1 *
                    (bt_u[ub + 846] - 2.0 * bt_u[ub + 1] + bt_u[ub - 844]) +
                    bt_zzcon2 * (bt_us[so + 169] - 2.0 * bt_us[so] +
                    bt_us[so - 169]) -
                    bt_tz2 * (bt_u[ub + 846] * wp1 - bt_u[ub - 844] * wm1)

                bt_rhs[ub + 2] = bt_rhs[ub + 2] + bt_dz3tz1 *
                    (bt_u[ub + 847] - 2.0 * bt_u[ub + 2] + bt_u[ub - 843]) +
                    bt_zzcon2 * (bt_vs[so + 169] - 2.0 * bt_vs[so] +
                    bt_vs[so - 169]) -
                    bt_tz2 * (bt_u[ub + 847] * wp1 - bt_u[ub - 843] * wm1)

                bt_rhs[ub + 3] = bt_rhs[ub + 3] + bt_dz4tz1 *
                    (bt_u[ub + 848] - 2.0 * bt_u[ub + 3] + bt_u[ub - 842]) +
                    (bt_zzcon2 * bt_con43) * (wp1 - 2.0 * wijk + wm1) -
                    bt_tz2 * (bt_u[ub + 848] * wp1 - bt_u[ub - 842] * wm1 +
                    (bt_u[ub + 849] - bt_square[so + 169] -
                    bt_u[ub - 841] + bt_square[so - 169]) * bt_c2)

                bt_rhs[ub + 4] = bt_rhs[ub + 4] + bt_dz5tz1 *
                    (bt_u[ub + 849] - 2.0 * bt_u[ub + 4] + bt_u[ub - 841]) +
                    bt_zzcon3 * (bt_qs[so + 169] - 2.0 * bt_qs[so] +
                    bt_qs[so - 169]) +
                    bt_zzcon4 * (wp1 * wp1 - 2.0 * wijk * wijk +
                    wm1 * wm1) +
                    bt_zzcon5 * (bt_u[ub + 849] * bt_rho_i[so + 169] -
                    2.0 * bt_u[ub + 4] * bt_rho_i[so] +
                    bt_u[ub - 841] * bt_rho_i[so - 169]) -
                    bt_tz2 * ((bt_c1 * bt_u[ub + 849] -
                    bt_c2 * bt_square[so + 169]) * wp1 -
                    (bt_c1 * bt_u[ub - 841] -
                    bt_c2 * bt_square[so - 169]) * wm1)
                i = i + 1
            }
            j = j + 1
        }

        // fourth-order zeta-direction dissipation
        k = k + 0
        let kb = 845 * k
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + kb
                m = 1
                while m <= 5 {
                    let mutval = 0.0
                    if k == 1 {
                        mutval = 5.0 * bt_u[o + (m - 1)] -
                            4.0 * bt_u[o + 845 + (m - 1)] +
                            bt_u[o + 1690 + (m - 1)]
                    } else {
                        if k == 2 {
                            mutval = -4.0 * bt_u[o - 845 + (m - 1)] +
                                6.0 * bt_u[o + (m - 1)] -
                                4.0 * bt_u[o + 845 + (m - 1)] +
                                bt_u[o + 1690 + (m - 1)]
                        } else {
                            if k == 9 {
                                mutval = bt_u[o - 1690 + (m - 1)] -
                                    4.0 * bt_u[o - 845 + (m - 1)] +
                                    6.0 * bt_u[o + (m - 1)] -
                                    4.0 * bt_u[o + 845 + (m - 1)]
                            } else {
                                if k == 10 {
                                    mutval = bt_u[o - 1690 + (m - 1)] -
                                        4.0 * bt_u[o - 845 + (m - 1)] +
                                        5.0 * bt_u[o + (m - 1)]
                                } else {
                                    mutval = bt_u[o - 1690 + (m - 1)] -
                                        4.0 * bt_u[o - 845 + (m - 1)] +
                                        6.0 * bt_u[o + (m - 1)] -
                                        4.0 * bt_u[o + 845 + (m - 1)] +
                                        bt_u[o + 1690 + (m - 1)]
                                }
                            }
                        }
                    }
                    bt_rhs[o + (m - 1)] = bt_rhs[o + (m - 1)] - bt_dssp * mutval
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // multiply the interior right hand side by dt
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let ub = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    bt_rhs[ub + (m - 1)] = bt_rhs[ub + (m - 1)] * bt_dt
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

// ---------------------------------------------------------------------
// Jacobians for the xi-direction line solve.
// fjac(m,n,pos) / njac(m,n,pos) at (m-1) + 5*(n-1) + 25*pos.
// ---------------------------------------------------------------------
function bt_x_jac(i: integer, j: integer, k: integer) -> unit {
    let o = i + 13 * j + 169 * k
    let ub = 5 * i + 65 * j + 845 * k
    let u1 = bt_u[ub]
    let u2 = bt_u[ub + 1]
    let u3 = bt_u[ub + 2]
    let u4 = bt_u[ub + 3]
    let u5 = bt_u[ub + 4]
    let qs = bt_qs[o]
    let sq = bt_square[o]
    let tmp1 = bt_rho_i[o]
    let tmp2 = tmp1 * tmp1
    let tmp3 = tmp1 * tmp2
    let p = 25 * i

    bt_fjac[p] = 0.0
    bt_fjac[p + 1] = 1.0
    bt_fjac[p + 2] = 0.0
    bt_fjac[p + 3] = 0.0
    bt_fjac[p + 4] = 0.0

    bt_fjac[p + 5] = -(u2 * tmp2 * u2) + bt_c2 * qs
    bt_fjac[p + 6] = (2.0 - bt_c2) * (u2 / u1)
    bt_fjac[p + 7] = -bt_c2 * (u3 * tmp1)
    bt_fjac[p + 8] = -bt_c2 * (u4 * tmp1)
    bt_fjac[p + 9] = bt_c2

    bt_fjac[p + 10] = -(u2 * u3) * tmp2
    bt_fjac[p + 11] = u3 * tmp1
    bt_fjac[p + 12] = u2 * tmp1
    bt_fjac[p + 13] = 0.0
    bt_fjac[p + 14] = 0.0

    bt_fjac[p + 15] = -(u2 * u4) * tmp2
    bt_fjac[p + 16] = u4 * tmp1
    bt_fjac[p + 17] = 0.0
    bt_fjac[p + 18] = u2 * tmp1
    bt_fjac[p + 19] = 0.0

    bt_fjac[p + 20] = (bt_c2 * 2.0 * sq - bt_c1 * u5) * (u2 * tmp2)
    bt_fjac[p + 21] = bt_c1 * u5 * tmp1 -
        bt_c2 * (u2 * u2 * tmp2 + qs)
    bt_fjac[p + 22] = -bt_c2 * (u3 * u2) * tmp2
    bt_fjac[p + 23] = -bt_c2 * (u4 * u2) * tmp2
    bt_fjac[p + 24] = bt_c1 * (u2 * tmp1)

    bt_njac[p] = 0.0
    bt_njac[p + 1] = 0.0
    bt_njac[p + 2] = 0.0
    bt_njac[p + 3] = 0.0
    bt_njac[p + 4] = 0.0

    bt_njac[p + 5] = -bt_con43 * bt_c3c4 * tmp2 * u2
    bt_njac[p + 6] = bt_con43 * bt_c3c4 * tmp1
    bt_njac[p + 7] = 0.0
    bt_njac[p + 8] = 0.0
    bt_njac[p + 9] = 0.0

    bt_njac[p + 10] = -bt_c3c4 * tmp2 * u3
    bt_njac[p + 11] = 0.0
    bt_njac[p + 12] = bt_c3c4 * tmp1
    bt_njac[p + 13] = 0.0
    bt_njac[p + 14] = 0.0

    bt_njac[p + 15] = -bt_c3c4 * tmp2 * u4
    bt_njac[p + 16] = 0.0
    bt_njac[p + 17] = 0.0
    bt_njac[p + 18] = bt_c3c4 * tmp1
    bt_njac[p + 19] = 0.0

    bt_njac[p + 20] = -(bt_con43 * bt_c3c4 - bt_c1345) * tmp3 * (u2 * u2) -
        (bt_c3c4 - bt_c1345) * tmp3 * (u3 * u3) -
        (bt_c3c4 - bt_c1345) * tmp3 * (u4 * u4) -
        bt_c1345 * tmp2 * u5
    bt_njac[p + 21] = (bt_con43 * bt_c3c4 - bt_c1345) * tmp2 * u2
    bt_njac[p + 22] = (bt_c3c4 - bt_c1345) * tmp2 * u3
    bt_njac[p + 23] = (bt_c3c4 - bt_c1345) * tmp2 * u4
    bt_njac[p + 24] = bt_c1345 * tmp1
}

// ---------------------------------------------------------------------
// Jacobians for the eta-direction line solve.
// ---------------------------------------------------------------------
function bt_y_jac(i: integer, j: integer, k: integer) -> unit {
    let o = i + 13 * j + 169 * k
    let ub = 5 * i + 65 * j + 845 * k
    let u1 = bt_u[ub]
    let u2 = bt_u[ub + 1]
    let u3 = bt_u[ub + 2]
    let u4 = bt_u[ub + 3]
    let u5 = bt_u[ub + 4]
    let qs = bt_qs[o]
    let sq = bt_square[o]
    let tmp1 = bt_rho_i[o]
    let tmp2 = tmp1 * tmp1
    let tmp3 = tmp1 * tmp2
    let p = 25 * j

    bt_fjac[p] = 0.0
    bt_fjac[p + 1] = 0.0
    bt_fjac[p + 2] = 1.0
    bt_fjac[p + 3] = 0.0
    bt_fjac[p + 4] = 0.0

    bt_fjac[p + 5] = -(u2 * u3) * tmp2
    bt_fjac[p + 6] = u3 * tmp1
    bt_fjac[p + 7] = u2 * tmp1
    bt_fjac[p + 8] = 0.0
    bt_fjac[p + 9] = 0.0

    bt_fjac[p + 10] = -(u3 * u3 * tmp2) + bt_c2 * qs
    bt_fjac[p + 11] = -bt_c2 * u2 * tmp1
    bt_fjac[p + 12] = (2.0 - bt_c2) * u3 * tmp1
    bt_fjac[p + 13] = -bt_c2 * u4 * tmp1
    bt_fjac[p + 14] = bt_c2

    bt_fjac[p + 15] = -(u3 * u4) * tmp2
    bt_fjac[p + 16] = 0.0
    bt_fjac[p + 17] = u4 * tmp1
    bt_fjac[p + 18] = u3 * tmp1
    bt_fjac[p + 19] = 0.0

    bt_fjac[p + 20] = (bt_c2 * 2.0 * sq - bt_c1 * u5) * u3 * tmp2
    bt_fjac[p + 21] = -bt_c2 * u2 * u3 * tmp2
    bt_fjac[p + 22] = bt_c1 * u5 * tmp1 -
        bt_c2 * (qs + u3 * u3 * tmp2)
    bt_fjac[p + 23] = -bt_c2 * (u3 * u4) * tmp2
    bt_fjac[p + 24] = bt_c1 * u3 * tmp1

    bt_njac[p] = 0.0
    bt_njac[p + 1] = 0.0
    bt_njac[p + 2] = 0.0
    bt_njac[p + 3] = 0.0
    bt_njac[p + 4] = 0.0

    bt_njac[p + 5] = -bt_c3c4 * tmp2 * u2
    bt_njac[p + 6] = bt_c3c4 * tmp1
    bt_njac[p + 7] = 0.0
    bt_njac[p + 8] = 0.0
    bt_njac[p + 9] = 0.0

    bt_njac[p + 10] = -bt_con43 * bt_c3c4 * tmp2 * u3
    bt_njac[p + 11] = 0.0
    bt_njac[p + 12] = bt_con43 * bt_c3c4 * tmp1
    bt_njac[p + 13] = 0.0
    bt_njac[p + 14] = 0.0

    bt_njac[p + 15] = -bt_c3c4 * tmp2 * u4
    bt_njac[p + 16] = 0.0
    bt_njac[p + 17] = 0.0
    bt_njac[p + 18] = bt_c3c4 * tmp1
    bt_njac[p + 19] = 0.0

    bt_njac[p + 20] = -(bt_c3c4 - bt_c1345) * tmp3 * (u2 * u2) -
        (bt_con43 * bt_c3c4 - bt_c1345) * tmp3 * (u3 * u3) -
        (bt_c3c4 - bt_c1345) * tmp3 * (u4 * u4) -
        bt_c1345 * tmp2 * u5
    bt_njac[p + 21] = (bt_c3c4 - bt_c1345) * tmp2 * u2
    bt_njac[p + 22] = (bt_con43 * bt_c3c4 - bt_c1345) * tmp2 * u3
    bt_njac[p + 23] = (bt_c3c4 - bt_c1345) * tmp2 * u4
    bt_njac[p + 24] = bt_c1345 * tmp1
}

// ---------------------------------------------------------------------
// Jacobians for the zeta-direction line solve.
// ---------------------------------------------------------------------
function bt_z_jac(i: integer, j: integer, k: integer) -> unit {
    let o = i + 13 * j + 169 * k
    let ub = 5 * i + 65 * j + 845 * k
    let u1 = bt_u[ub]
    let u2 = bt_u[ub + 1]
    let u3 = bt_u[ub + 2]
    let u4 = bt_u[ub + 3]
    let u5 = bt_u[ub + 4]
    let qs = bt_qs[o]
    let sq = bt_square[o]
    let tmp1 = 1.0 / u1
    let tmp2 = tmp1 * tmp1
    let tmp3 = tmp1 * tmp2
    let p = 25 * k

    bt_fjac[p] = 0.0
    bt_fjac[p + 1] = 0.0
    bt_fjac[p + 2] = 0.0
    bt_fjac[p + 3] = 1.0
    bt_fjac[p + 4] = 0.0

    bt_fjac[p + 5] = -(u2 * u4) * tmp2
    bt_fjac[p + 6] = u4 * tmp1
    bt_fjac[p + 7] = 0.0
    bt_fjac[p + 8] = u2 * tmp1
    bt_fjac[p + 9] = 0.0

    bt_fjac[p + 10] = -(u3 * u4) * tmp2
    bt_fjac[p + 11] = 0.0
    bt_fjac[p + 12] = u4 * tmp1
    bt_fjac[p + 13] = u3 * tmp1
    bt_fjac[p + 14] = 0.0

    bt_fjac[p + 15] = -(u4 * u4 * tmp2) + bt_c2 * qs
    bt_fjac[p + 16] = -bt_c2 * u2 * tmp1
    bt_fjac[p + 17] = -bt_c2 * u3 * tmp1
    bt_fjac[p + 18] = (2.0 - bt_c2) * u4 * tmp1
    bt_fjac[p + 19] = bt_c2

    bt_fjac[p + 20] = (bt_c2 * 2.0 * sq - bt_c1 * u5) * u4 * tmp2
    bt_fjac[p + 21] = -bt_c2 * (u2 * u4) * tmp2
    bt_fjac[p + 22] = -bt_c2 * (u3 * u4) * tmp2
    bt_fjac[p + 23] = bt_c1 * (u5 * tmp1) -
        bt_c2 * (qs + u4 * u4 * tmp2)
    bt_fjac[p + 24] = bt_c1 * u4 * tmp1

    bt_njac[p] = 0.0
    bt_njac[p + 1] = 0.0
    bt_njac[p + 2] = 0.0
    bt_njac[p + 3] = 0.0
    bt_njac[p + 4] = 0.0

    bt_njac[p + 5] = -bt_c3c4 * tmp2 * u2
    bt_njac[p + 6] = bt_c3c4 * tmp1
    bt_njac[p + 7] = 0.0
    bt_njac[p + 8] = 0.0
    bt_njac[p + 9] = 0.0

    bt_njac[p + 10] = -bt_c3c4 * tmp2 * u3
    bt_njac[p + 11] = 0.0
    bt_njac[p + 12] = bt_c3c4 * tmp1
    bt_njac[p + 13] = 0.0
    bt_njac[p + 14] = 0.0

    bt_njac[p + 15] = -bt_con43 * bt_c3c4 * tmp2 * u4
    bt_njac[p + 16] = 0.0
    bt_njac[p + 17] = 0.0
    bt_njac[p + 18] = bt_con43 * bt_c3c4 * tmp1
    bt_njac[p + 19] = 0.0

    bt_njac[p + 20] = -(bt_c3c4 - bt_c1345) * tmp3 * (u2 * u2) -
        (bt_c3c4 - bt_c1345) * tmp3 * (u3 * u3) -
        (bt_con43 * bt_c3c4 - bt_c1345) * tmp3 * (u4 * u4) -
        bt_c1345 * tmp2 * u5
    bt_njac[p + 21] = (bt_c3c4 - bt_c1345) * tmp2 * u2
    bt_njac[p + 22] = (bt_c3c4 - bt_c1345) * tmp2 * u3
    bt_njac[p + 23] = (bt_con43 * bt_c3c4 - bt_c1345) * tmp2 * u4
    bt_njac[p + 24] = bt_c1345 * tmp1
}

// ---------------------------------------------------------------------
// lhsinit: zero the first and last block columns, identity diagonals.
// ---------------------------------------------------------------------
function bt_lhsinit() -> unit {
    let mutable m = 1
    let mutable n = 1
    while m <= 5 {
        n = 1
        while n <= 5 {
            let jj = (m - 1) + 5 * (n - 1)
            bt_lhs[jj + 0 + 75 * 0] = 0.0
            bt_lhs[jj + 25 + 75 * 0] = 0.0
            bt_lhs[jj + 50 + 75 * 0] = 0.0
            bt_lhs[jj + 0 + 75 * 11] = 0.0
            bt_lhs[jj + 25 + 75 * 11] = 0.0
            bt_lhs[jj + 50 + 75 * 11] = 0.0
            n = n + 1
        }
        m = m + 1
    }
    m = 1
    while m <= 5 {
        bt_lhs[(m - 1) + 5 * (m - 1) + 25 + 75 * 0] = 1.0
        bt_lhs[(m - 1) + 5 * (m - 1) + 25 + 75 * 11] = 1.0
        m = m + 1
    }
}

// Forward/backward block-tridiagonal factorization for one line.
// d = 1 (xi), 2 (eta), 3 (zeta) selects the diagonal coefficients.
function bt_form_lhs(d: integer) -> unit {
    let mutable tmp1 = 0.0
    let mutable tmp2 = 0.0
    if d == 1 {
        tmp1 = bt_dt * bt_tx1
        tmp2 = bt_dt * bt_tx2
    } else {
        if d == 2 {
            tmp1 = bt_dt * bt_ty1
            tmp2 = bt_dt * bt_ty2
        } else {
            tmp1 = bt_dt * bt_tz1
            tmp2 = bt_dt * bt_tz2
        }
    }
    let db = 5 * (d - 1)
    let t2 = tmp1 * 2.0
    let mutable i = 1
    let mutable m = 1
    let mutable n = 1
    while i <= 10 {
        let ai = 25 * (i - 1)
        let bi = 25 * i
        let ci = 25 * (i + 1)
        let la = 75 * i
        let lb = 25 + 75 * i
        let lc = 50 + 75 * i
        m = 1
        while m <= 5 {
            let dm = bt_dx[db + (m - 1)]
            let t1dm = tmp1 * dm
            let t2dm = t2 * dm
            n = 1
            while n <= 5 {
                // lhs is column-major; fjac/njac are stored row-major.
                let jl = (m - 1) + 5 * (n - 1)
                let jf = 5 * (m - 1) + (n - 1)
                let muta = -tmp2 * bt_fjac[jf + ai] - tmp1 * bt_njac[jf + ai]
                if m == n { muta = muta - t1dm }
                bt_lhs[jl + la] = muta
                let mutb = t2 * bt_njac[jf + bi]
                if m == n { mutb = 1.0 + mutb + t2dm }
                bt_lhs[jl + lb] = mutb
                let mutc = tmp2 * bt_fjac[jf + ci] - tmp1 * bt_njac[jf + ci]
                if m == n { mutc = mutc - t1dm }
                bt_lhs[jl + lc] = mutc
                n = n + 1
            }
            m = m + 1
        }
        i = i + 1
    }
}

// B(pos) = B^-1(pos); C(pos) = B^-1(pos)*C(pos); r = B^-1(pos)*r.
function bt_binvcrhs(pos: integer, rb: integer) -> unit {
    let pb = 25 + 75 * pos
    let pc = 50 + 75 * pos
    let mutable kk = 1
    let mutable m = 1
    let mutable n = 1
    while kk <= 5 {
        let pivot = 1.0 / bt_lhs[(kk - 1) + 5 * (kk - 1) + pb]
        n = kk + 1
        while n <= 5 {
            let idx = (kk - 1) + 5 * (n - 1) + pb
            bt_lhs[idx] = bt_lhs[idx] * pivot
            n = n + 1
        }
        n = 1
        while n <= 5 {
            let idx = (kk - 1) + 5 * (n - 1) + pc
            bt_lhs[idx] = bt_lhs[idx] * pivot
            n = n + 1
        }
        bt_rhs[rb + (kk - 1)] = bt_rhs[rb + (kk - 1)] * pivot
        m = 1
        while m <= 5 {
            if m != kk {
                let coeff = bt_lhs[(m - 1) + 5 * (kk - 1) + pb]
                n = kk + 1
                while n <= 5 {
                    let ib = (m - 1) + 5 * (n - 1) + pb
                    bt_lhs[ib] = bt_lhs[ib] - coeff *
                        bt_lhs[(kk - 1) + 5 * (n - 1) + pb]
                    n = n + 1
                }
                n = 1
                while n <= 5 {
                    let ic = (m - 1) + 5 * (n - 1) + pc
                    bt_lhs[ic] = bt_lhs[ic] - coeff *
                        bt_lhs[(kk - 1) + 5 * (n - 1) + pc]
                    n = n + 1
                }
                bt_rhs[rb + (m - 1)] = bt_rhs[rb + (m - 1)] -
                    coeff * bt_rhs[rb + (kk - 1)]
            }
            m = m + 1
        }
        kk = kk + 1
    }
}

// B(pos) = B^-1(pos), r = B^-1(pos)*r.
function bt_binvrhs(pos: integer, rb: integer) -> unit {
    let pb = 25 + 75 * pos
    let mutable kk = 1
    let mutable m = 1
    let mutable n = 1
    while kk <= 5 {
        let pivot = 1.0 / bt_lhs[(kk - 1) + 5 * (kk - 1) + pb]
        n = kk + 1
        while n <= 5 {
            let idx = (kk - 1) + 5 * (n - 1) + pb
            bt_lhs[idx] = bt_lhs[idx] * pivot
            n = n + 1
        }
        bt_rhs[rb + (kk - 1)] = bt_rhs[rb + (kk - 1)] * pivot
        m = 1
        while m <= 5 {
            if m != kk {
                let coeff = bt_lhs[(m - 1) + 5 * (kk - 1) + pb]
                n = kk + 1
                while n <= 5 {
                    let ib = (m - 1) + 5 * (n - 1) + pb
                    bt_lhs[ib] = bt_lhs[ib] - coeff *
                        bt_lhs[(kk - 1) + 5 * (n - 1) + pb]
                    n = n + 1
                }
                bt_rhs[rb + (m - 1)] = bt_rhs[rb + (m - 1)] -
                    coeff * bt_rhs[rb + (kk - 1)]
            }
            m = m + 1
        }
        kk = kk + 1
    }
}

// dst = dst - A(pos)*src.
function bt_matvec_sub(apos: integer, src: integer, dst: integer) -> unit {
    let pa = 75 * apos
    let mutable m = 1
    let mutable n = 1
    while m <= 5 {
        let mutable s = bt_rhs[dst + (m - 1)]
        n = 1
        while n <= 5 {
            s = s - bt_lhs[(m - 1) + 5 * (n - 1) + pa] *
                bt_rhs[src + (n - 1)]
            n = n + 1
        }
        bt_rhs[dst + (m - 1)] = s
        m = m + 1
    }
}

// bb(bpos) = bb(bpos) - aa(apos)*cc(cpos).
function bt_matmul_sub(apos: integer, cpos: integer, bpos: integer) -> unit {
    let pa = 75 * apos
    let ps = 50 + 75 * cpos
    let pd = 25 + 75 * bpos
    let mutable m = 1
    let mutable n = 1
    let mutable k = 1
    while m <= 5 {
        n = 1
        while n <= 5 {
            let mutable s = bt_lhs[(m - 1) + 5 * (n - 1) + pd]
            k = 1
            while k <= 5 {
                s = s - bt_lhs[(m - 1) + 5 * (k - 1) + pa] *
                    bt_lhs[(k - 1) + 5 * (n - 1) + ps]
                k = k + 1
            }
            bt_lhs[(m - 1) + 5 * (n - 1) + pd] = s
            n = n + 1
        }
        m = m + 1
    }
}


function bt_x_solve() -> unit {
    let mutable i = 0
    let mutable j = 1
    let mutable k = 1
    let mutable m = 1
    let mutable n = 1
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            let jb = 65 * j + 845 * k
            i = 0
            while i <= 11 {
                bt_x_jac(i, j, k)
                i = i + 1
            }
            bt_lhsinit()
            bt_form_lhs(1)
            bt_binvcrhs(0, jb)
            i = 1
            while i <= 10 {
                bt_matvec_sub(i, 5 * (i - 1) + jb, 5 * i + jb)
                bt_matmul_sub(i, i - 1, i)
                bt_binvcrhs(i, 5 * i + jb)
                i = i + 1
            }
            bt_matvec_sub(11, 5 * 10 + jb, 5 * 11 + jb)
            bt_matmul_sub(1, 10, 11)
            bt_binvrhs(11, 5 * 11 + jb)
            i = 10
            while i >= 0 {
                let rb = 5 * i + jb
                let rb1 = 5 * (i + 1) + jb
                m = 1
                while m <= 5 {
                    let mutable s = bt_rhs[rb + (m - 1)]
                    n = 1
                    while n <= 5 {
                        s = s - bt_lhs[(m - 1) + 5 * (n - 1) + 50 + 75 * i] *
                            bt_rhs[rb1 + (n - 1)]
                        n = n + 1
                    }
                    bt_rhs[rb + (m - 1)] = s
                    m = m + 1
                }
                i = i - 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function bt_y_solve() -> unit {
    let mutable i = 1
    let mutable j = 0
    let mutable k = 1
    let mutable m = 1
    let mutable n = 1
    k = 1
    while k <= 10 {
        i = 1
        while i <= 10 {
            let ib = 5 * i + 845 * k
            j = 0
            while j <= 11 {
                bt_y_jac(i, j, k)
                j = j + 1
            }
            bt_lhsinit()
            bt_form_lhs(2)
            bt_binvcrhs(0, ib)
            j = 1
            while j <= 10 {
                bt_matvec_sub(j, 65 * (j - 1) + ib, 65 * j + ib)
                bt_matmul_sub(j, j - 1, j)
                bt_binvcrhs(j, 65 * j + ib)
                j = j + 1
            }
            bt_matvec_sub(11, 65 * 10 + ib, 65 * 11 + ib)
            bt_matmul_sub(1, 10, 11)
            bt_binvrhs(11, 65 * 11 + ib)
            j = 10
            while j >= 0 {
                let rb = 65 * j + ib
                let rb1 = 65 * (j + 1) + ib
                m = 1
                while m <= 5 {
                    let mutable s = bt_rhs[rb + (m - 1)]
                    n = 1
                    while n <= 5 {
                        s = s - bt_lhs[(m - 1) + 5 * (n - 1) + 50 + 75 * j] *
                            bt_rhs[rb1 + (n - 1)]
                        n = n + 1
                    }
                    bt_rhs[rb + (m - 1)] = s
                    m = m + 1
                }
                j = j - 1
            }
            i = i + 1
        }
        k = k + 1
    }
}

function bt_z_solve() -> unit {
    let mutable i = 1
    let mutable j = 1
    let mutable k = 0
    let mutable m = 1
    let mutable n = 1
    j = 1
    while j <= 10 {
        i = 1
        while i <= 10 {
            let zb = 5 * i + 65 * j
            k = 0
            while k <= 11 {
                bt_z_jac(i, j, k)
                k = k + 1
            }
            bt_lhsinit()
            bt_form_lhs(3)
            bt_binvcrhs(0, zb)
            k = 1
            while k <= 10 {
                bt_matvec_sub(k, 845 * (k - 1) + zb, 845 * k + zb)
                bt_matmul_sub(k, k - 1, k)
                bt_binvcrhs(k, 845 * k + zb)
                k = k + 1
            }
            bt_matvec_sub(11, 845 * 10 + zb, 845 * 11 + zb)
            bt_matmul_sub(1, 10, 11)
            bt_binvrhs(11, 845 * 11 + zb)
            k = 10
            while k >= 0 {
                let rb = 845 * k + zb
                let rb1 = 845 * (k + 1) + zb
                m = 1
                while m <= 5 {
                    let mutable s = bt_rhs[rb + (m - 1)]
                    n = 1
                    while n <= 5 {
                        s = s - bt_lhs[(m - 1) + 5 * (n - 1) + 50 + 75 * k] *
                            bt_rhs[rb1 + (n - 1)]
                        n = n + 1
                    }
                    bt_rhs[rb + (m - 1)] = s
                    m = m + 1
                }
                k = k - 1
            }
            i = i + 1
        }
        j = j + 1
    }
}

function bt_add() -> unit {
    let mutable i = 1
    let mutable j = 1
    let mutable k = 1
    let mutable m = 1
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let ub = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    bt_u[ub + (m - 1)] = bt_u[ub + (m - 1)] + bt_rhs[ub + (m - 1)]
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function bt_adi() -> unit {
    bt_compute_rhs()
    bt_x_solve()
    bt_y_solve()
    bt_z_solve()
    bt_add()
}

// ---------------------------------------------------------------------
// Verification norms.
// ---------------------------------------------------------------------
function bt_error_norm() -> unit {
    let mutable i = 0
    let mutable j = 0
    let mutable k = 0
    let mutable m = 1
    m = 1
    while m <= 5 {
        bt_xce[m - 1] = 0.0
        m = m + 1
    }
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * bt_dnzm1
        j = 0
        while j <= 11 {
            let eta = (j as Float) * bt_dnym1
            i = 0
            while i <= 11 {
                let xi = (i as Float) * bt_dnxm1
                bt_exact_solution(xi, eta, zeta)
                let o = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let add = bt_u[o + (m - 1)] - bt_dtmp[m - 1]
                    bt_xce[m - 1] = bt_xce[m - 1] + add * add
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
    m = 1
    while m <= 5 {
        bt_xce[m - 1] = bt_xce[m - 1] / 10.0
        bt_xce[m - 1] = bt_xce[m - 1] / 10.0
        bt_xce[m - 1] = bt_xce[m - 1] / 10.0
        bt_xce[m - 1] = sqrt(bt_xce[m - 1])
        m = m + 1
    }
}

function bt_rhs_norm() -> unit {
    let mutable i = 1
    let mutable j = 1
    let mutable k = 1
    let mutable m = 1
    m = 1
    while m <= 5 {
        bt_xcr[m - 1] = 0.0
        m = m + 1
    }
    k = 1
    while k <= 10 {
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let add = bt_rhs[o + (m - 1)]
                    bt_xcr[m - 1] = bt_xcr[m - 1] + add * add
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
    m = 1
    while m <= 5 {
        bt_xcr[m - 1] = bt_xcr[m - 1] / 10.0
        bt_xcr[m - 1] = bt_xcr[m - 1] / 10.0
        bt_xcr[m - 1] = bt_xcr[m - 1] / 10.0
        bt_xcr[m - 1] = sqrt(bt_xcr[m - 1])
        m = m + 1
    }
}

function bt_verify() -> unit {
    bt_error_norm()
    bt_compute_rhs()
    bt_rhs_norm()
    let mutable m = 1
    while m <= 5 {
        bt_xcr[m - 1] = bt_xcr[m - 1] / bt_dt
        m = m + 1
    }

    // class S reference values for 12x12x12 after 60 time steps, dt = 1e-2
    bt_xcrref[0] = 1.7034283709541311e-01
    bt_xcrref[1] = 1.2975252070034097e-02
    bt_xcrref[2] = 3.2527926989486055e-02
    bt_xcrref[3] = 2.6436421275166801e-02
    bt_xcrref[4] = 1.9211784131744430e-01
    bt_xceref[0] = 4.9976913345811579e-04
    bt_xceref[1] = 4.5195666782961927e-05
    bt_xceref[2] = 7.3973765172921357e-05
    bt_xceref[3] = 7.3821238632439731e-05
    bt_xceref[4] = 8.9269630987491446e-04

    let mutable verified = 1
    if fabs(bt_dt - 0.01) > 1.0e-8 { verified = 0 }
    m = 1
    while m <= 5 {
        let d1 = fabs((bt_xcr[m - 1] - bt_xcrref[m - 1]) / bt_xcrref[m - 1])
        let d2 = fabs((bt_xce[m - 1] - bt_xceref[m - 1]) / bt_xceref[m - 1])
        if d1 > 1.0e-8 { verified = 0 }
        if d2 > 1.0e-8 { verified = 0 }
        m = m + 1
    }

    println(" Verification being performed for class S")
    println(" accuracy setting for epsilon =  0.1000000000000E-07")
    println(" Comparison of RMS-norms of residual")
    m = 1
    while m <= 5 {
        println(" RMS residual " + to_string(m) + " " +
            format_float(bt_xcr[m - 1], 17))
        m = m + 1
    }
    println(" Comparison of RMS-norms of solution error")
    m = 1
    while m <= 5 {
        println(" RMS error " + to_string(m) + " " +
            format_float(bt_xce[m - 1], 17))
        m = m + 1
    }
    if verified == 1 {
        println(" Verification = SUCCESSFUL")
    } else {
        println(" Verification = UNSUCCESSFUL")
    }
}

function main() -> integer {
    bt_set_constants()
    bt_initialize()
    bt_exact_rhs()

    // one time step warms the code up, then reinitialize
    bt_adi()
    bt_initialize()

    println(" NAS Parallel Benchmarks (NPB3.3-SER) - BT Benchmark")
    println("")
    println(" No input file inputbt.data. Using compiled defaults")
    println(" Size:   12x  12x  12")
    println(" Iterations:   60    dt:   0.010000")
    println("")

    let mutable step = 1
    while step <= 60 {
        if step == 1 || step % 20 == 0 {
            println(" Time step    " + to_string(step))
        }
        bt_adi()
        step = step + 1
    }

    bt_verify()
    return 0
}
