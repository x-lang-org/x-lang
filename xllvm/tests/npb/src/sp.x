// NAS Parallel Benchmarks 3.3 (serial) -- SP, class S.
// Port of NPB3.3-SER/SP (sp.f, set_constants.f, exact_solution.f,
// exact_rhs.f, initialize.f, rhs.f, txinvr.f, x_solve.f, y_solve.f,
// z_solve.f, ninvr.f, pinvr.f, tzetar.f, add.f, adi.f, error.f, verify.f).
// 12x12x12 grid, 100 time steps, dt = 0.015.
//
// Flat-array layout follows Fortran column-major order:
//   u/rhs/forcing(m,i,j,k) at (m-1) + 5*i + 65*j + 845*k    (5x13x13x12)
//   us/.../speed(i,j,k)    at i + 13*j + 169*k              (13x13x12)
//   lhs/lhsp/lhsm(m,i,j)   at (m-1) + 5*i + 65*j            (5x13x13)
//   ue/buf(i,m) at i + 13*(m-1); cv/... (i) at i
//   ce(m,n) at (m-1)*13 + (n-1)
//   Pface(m,d,ix) at (m-1) + 5*(d-1) + 15*(ix-1)

// ---------------- fields ----------------
let sp_u = array_filled_double(10140, 0.0)
let sp_rhs = array_filled_double(10140, 0.0)
let sp_forcing = array_filled_double(10140, 0.0)
let sp_us = array_filled_double(2028, 0.0)
let sp_vs = array_filled_double(2028, 0.0)
let sp_ws = array_filled_double(2028, 0.0)
let sp_qs = array_filled_double(2028, 0.0)
let sp_rho_i = array_filled_double(2028, 0.0)
let sp_speed = array_filled_double(2028, 0.0)
let sp_square = array_filled_double(2028, 0.0)

// ---------------- pentadiagonal work ----------------
let sp_lhs = array_filled_double(845, 0.0)
let sp_lhsp = array_filled_double(845, 0.0)
let sp_lhsm = array_filled_double(845, 0.0)

// ---------------- 1-D work arrays ----------------
let sp_cv = array_filled_double(13, 0.0)
let sp_rhon = array_filled_double(13, 0.0)
let sp_rhoq = array_filled_double(13, 0.0)
let sp_rhos = array_filled_double(13, 0.0)
let sp_cuf = array_filled_double(13, 0.0)
let sp_q = array_filled_double(13, 0.0)
let sp_ue = array_filled_double(65, 0.0)
let sp_buf = array_filled_double(65, 0.0)

// ---------------- exact-solution coefficients ----------------
let sp_ce = array_filled_double(65, 0.0)
let sp_dtmp = array_filled_double(5, 0.0)
let sp_pface = array_filled_double(30, 0.0)

// ---------------- norms ----------------
let sp_xce = array_filled_double(5, 0.0)
let sp_xcr = array_filled_double(5, 0.0)
let sp_xceref = array_filled_double(5, 0.0)
let sp_xcrref = array_filled_double(5, 0.0)

// ---------------- constants ----------------
let sp_dt = 0.015
let sp_dnxm1 = 0.0
let sp_dnym1 = 0.0
let sp_dnzm1 = 0.0
let sp_c1 = 0.0
let sp_c2 = 0.0
let sp_c3 = 0.0
let sp_c4 = 0.0
let sp_c5 = 0.0
let sp_bt = 0.0
let sp_c1c2 = 0.0
let sp_c1c5 = 0.0
let sp_c3c4 = 0.0
let sp_c1345 = 0.0
let sp_conz1 = 0.0
let sp_tx1 = 0.0
let sp_tx2 = 0.0
let sp_tx3 = 0.0
let sp_ty1 = 0.0
let sp_ty2 = 0.0
let sp_ty3 = 0.0
let sp_tz1 = 0.0
let sp_tz2 = 0.0
let sp_tz3 = 0.0
let sp_dx1 = 0.0
let sp_dx2 = 0.0
let sp_dx3 = 0.0
let sp_dx4 = 0.0
let sp_dx5 = 0.0
let sp_dy1 = 0.0
let sp_dy2 = 0.0
let sp_dy3 = 0.0
let sp_dy4 = 0.0
let sp_dy5 = 0.0
let sp_dz1 = 0.0
let sp_dz2 = 0.0
let sp_dz3 = 0.0
let sp_dz4 = 0.0
let sp_dz5 = 0.0
let sp_dssp = 0.0
let sp_dxmax = 0.0
let sp_dymax = 0.0
let sp_dzmax = 0.0
let sp_xxcon1 = 0.0
let sp_xxcon2 = 0.0
let sp_xxcon3 = 0.0
let sp_xxcon4 = 0.0
let sp_xxcon5 = 0.0
let sp_yycon1 = 0.0
let sp_yycon2 = 0.0
let sp_yycon3 = 0.0
let sp_yycon4 = 0.0
let sp_yycon5 = 0.0
let sp_zzcon1 = 0.0
let sp_zzcon2 = 0.0
let sp_zzcon3 = 0.0
let sp_zzcon4 = 0.0
let sp_zzcon5 = 0.0
let sp_dx1tx1 = 0.0
let sp_dx2tx1 = 0.0
let sp_dx3tx1 = 0.0
let sp_dx4tx1 = 0.0
let sp_dx5tx1 = 0.0
let sp_dy1ty1 = 0.0
let sp_dy2ty1 = 0.0
let sp_dy3ty1 = 0.0
let sp_dy4ty1 = 0.0
let sp_dy5ty1 = 0.0
let sp_dz1tz1 = 0.0
let sp_dz2tz1 = 0.0
let sp_dz3tz1 = 0.0
let sp_dz4tz1 = 0.0
let sp_dz5tz1 = 0.0
let sp_dttx1 = 0.0
let sp_dttx2 = 0.0
let sp_dtty1 = 0.0
let sp_dtty2 = 0.0
let sp_dttz1 = 0.0
let sp_dttz2 = 0.0
let sp_c2dttx1 = 0.0
let sp_c2dtty1 = 0.0
let sp_c2dttz1 = 0.0
let sp_dtdssp = 0.0
let sp_comz1 = 0.0
let sp_comz4 = 0.0
let sp_comz5 = 0.0
let sp_comz6 = 0.0
let sp_c3c4tx3 = 0.0
let sp_c3c4ty3 = 0.0
let sp_c3c4tz3 = 0.0
let sp_c2iv = 0.0
let sp_con43 = 0.0
let sp_con16 = 0.0

function sp_max4(a: Float, b: Float, c: Float, d: Float) -> Float {
    let mutable r = a
    if b > r { r = b }
    if c > r { r = c }
    if d > r { r = d }
    return r
}

function sp_exact_solution(xi: Float, eta: Float, zeta: Float) -> unit {
    let mutable m = 1
    while m <= 5 {
        let b = (m - 1) * 13
        sp_dtmp[m - 1] = sp_ce[b]
            + xi * (sp_ce[b + 1] + xi * (sp_ce[b + 4] + xi * (sp_ce[b + 7] + xi * sp_ce[b + 10])))
            + eta * (sp_ce[b + 2] + eta * (sp_ce[b + 5] + eta * (sp_ce[b + 8] + eta * sp_ce[b + 11])))
            + zeta * (sp_ce[b + 3] + zeta * (sp_ce[b + 6] + zeta * (sp_ce[b + 9] + zeta * sp_ce[b + 12])))
        m = m + 1
    }
}

// lhsinit(ni, nj): zero lhs/lhsp/lhsm at positions 0 and ni, set diagonal to 1.
function sp_lhsinit(ni: integer, nj: integer) -> unit {
    let mutable j = 1
    while j <= nj {
        let mutable m = 1
        while m <= 5 {
            let o0 = (m - 1) + 65 * j
            let on = (m - 1) + 5 * ni + 65 * j
            sp_lhs[o0] = 0.0
            sp_lhsp[o0] = 0.0
            sp_lhsm[o0] = 0.0
            sp_lhs[on] = 0.0
            sp_lhsp[on] = 0.0
            sp_lhsm[on] = 0.0
            m = m + 1
        }
        let d0 = 2 + 65 * j
        let dn = 2 + 5 * ni + 65 * j
        sp_lhs[d0] = 1.0
        sp_lhsp[d0] = 1.0
        sp_lhsm[d0] = 1.0
        sp_lhs[dn] = 1.0
        sp_lhsp[dn] = 1.0
        sp_lhsm[dn] = 1.0
        j = j + 1
    }
}

// lhsinitj(nj, ni): same along the other index.
function sp_lhsinitj(nj: integer, ni: integer) -> unit {
    let mutable i = 1
    while i <= ni {
        let mutable m = 1
        while m <= 5 {
            let o0 = (m - 1) + 5 * i
            let on = (m - 1) + 5 * i + 65 * nj
            sp_lhs[o0] = 0.0
            sp_lhsp[o0] = 0.0
            sp_lhsm[o0] = 0.0
            sp_lhs[on] = 0.0
            sp_lhsp[on] = 0.0
            sp_lhsm[on] = 0.0
            m = m + 1
        }
        let d0 = 2 + 5 * i
        let dn = 2 + 5 * i + 65 * nj
        sp_lhs[d0] = 1.0
        sp_lhsp[d0] = 1.0
        sp_lhsm[d0] = 1.0
        sp_lhs[dn] = 1.0
        sp_lhsp[dn] = 1.0
        sp_lhsm[dn] = 1.0
        i = i + 1
    }
}

function sp_set_constants() -> unit {
    let ce = sp_ce
    ce[0] = 2.0
    ce[1] = 0.0
    ce[2] = 0.0
    ce[3] = 4.0
    ce[4] = 5.0
    ce[5] = 3.0
    ce[6] = 0.5
    ce[7] = 0.02
    ce[8] = 0.01
    ce[9] = 0.03
    ce[10] = 0.5
    ce[11] = 0.4
    ce[12] = 0.3

    ce[13] = 1.0
    ce[14] = 0.0
    ce[15] = 0.0
    ce[16] = 0.0
    ce[17] = 1.0
    ce[18] = 2.0
    ce[19] = 3.0
    ce[20] = 0.01
    ce[21] = 0.03
    ce[22] = 0.02
    ce[23] = 0.4
    ce[24] = 0.3
    ce[25] = 0.5

    ce[26] = 2.0
    ce[27] = 2.0
    ce[28] = 0.0
    ce[29] = 0.0
    ce[30] = 0.0
    ce[31] = 2.0
    ce[32] = 3.0
    ce[33] = 0.04
    ce[34] = 0.03
    ce[35] = 0.05
    ce[36] = 0.3
    ce[37] = 0.5
    ce[38] = 0.4

    ce[39] = 2.0
    ce[40] = 2.0
    ce[41] = 0.0
    ce[42] = 0.0
    ce[43] = 0.0
    ce[44] = 2.0
    ce[45] = 3.0
    ce[46] = 0.03
    ce[47] = 0.05
    ce[48] = 0.04
    ce[49] = 0.2
    ce[50] = 0.1
    ce[51] = 0.3

    ce[52] = 5.0
    ce[53] = 4.0
    ce[54] = 3.0
    ce[55] = 2.0
    ce[56] = 0.1
    ce[57] = 0.4
    ce[58] = 0.3
    ce[59] = 0.05
    ce[60] = 0.04
    ce[61] = 0.03
    ce[62] = 0.1
    ce[63] = 0.3
    ce[64] = 0.2

    let c1 = 1.4
    let c2 = 0.4
    let c3 = 0.1
    let c4 = 1.0
    let c5 = 1.4
    sp_c1 = c1
    sp_c2 = c2
    sp_c3 = c3
    sp_c4 = c4
    sp_c5 = c5

    sp_bt = sqrt(0.5)

    sp_dnxm1 = 1.0 / 11.0
    sp_dnym1 = 1.0 / 11.0
    sp_dnzm1 = 1.0 / 11.0

    let c1c5 = c1 * c5
    let c3c4 = c3 * c4
    sp_c1c2 = c1 * c2
    sp_c1c5 = c1c5
    sp_c3c4 = c3c4
    sp_c1345 = c1c5 * c3c4
    sp_conz1 = 1.0 - c1c5

    sp_tx1 = 1.0 / (sp_dnxm1 * sp_dnxm1)
    sp_tx2 = 1.0 / (2.0 * sp_dnxm1)
    sp_tx3 = 1.0 / sp_dnxm1
    sp_ty1 = 1.0 / (sp_dnym1 * sp_dnym1)
    sp_ty2 = 1.0 / (2.0 * sp_dnym1)
    sp_ty3 = 1.0 / sp_dnym1
    sp_tz1 = 1.0 / (sp_dnzm1 * sp_dnzm1)
    sp_tz2 = 1.0 / (2.0 * sp_dnzm1)
    sp_tz3 = 1.0 / sp_dnzm1

    sp_dx1 = 0.75
    sp_dx2 = 0.75
    sp_dx3 = 0.75
    sp_dx4 = 0.75
    sp_dx5 = 0.75
    sp_dy1 = 0.75
    sp_dy2 = 0.75
    sp_dy3 = 0.75
    sp_dy4 = 0.75
    sp_dy5 = 0.75
    sp_dz1 = 1.0
    sp_dz2 = 1.0
    sp_dz3 = 1.0
    sp_dz4 = 1.0
    sp_dz5 = 1.0

    sp_dxmax = sp_dx3
    if sp_dx4 > sp_dxmax { sp_dxmax = sp_dx4 }
    sp_dymax = sp_dy2
    if sp_dy4 > sp_dymax { sp_dymax = sp_dy4 }
    sp_dzmax = sp_dz2
    if sp_dz3 > sp_dzmax { sp_dzmax = sp_dz3 }

    let d1 = sp_dy1
    if sp_dz1 > d1 { d1 = sp_dz1 }
    if sp_dx1 > d1 { d1 = sp_dx1 }
    sp_dssp = 0.25 * d1

    sp_dttx1 = sp_dt * sp_tx1
    sp_dttx2 = sp_dt * sp_tx2
    sp_dtty1 = sp_dt * sp_ty1
    sp_dtty2 = sp_dt * sp_ty2
    sp_dttz1 = sp_dt * sp_tz1
    sp_dttz2 = sp_dt * sp_tz2

    sp_c2dttx1 = 2.0 * sp_dttx1
    sp_c2dtty1 = 2.0 * sp_dtty1
    sp_c2dttz1 = 2.0 * sp_dttz1

    sp_dtdssp = sp_dt * sp_dssp
    sp_comz1 = sp_dtdssp
    sp_comz4 = 4.0 * sp_dtdssp
    sp_comz5 = 5.0 * sp_dtdssp
    sp_comz6 = 6.0 * sp_dtdssp

    sp_c3c4tx3 = c3c4 * sp_tx3
    sp_c3c4ty3 = c3c4 * sp_ty3
    sp_c3c4tz3 = c3c4 * sp_tz3

    sp_dx1tx1 = sp_dx1 * sp_tx1
    sp_dx2tx1 = sp_dx2 * sp_tx1
    sp_dx3tx1 = sp_dx3 * sp_tx1
    sp_dx4tx1 = sp_dx4 * sp_tx1
    sp_dx5tx1 = sp_dx5 * sp_tx1
    sp_dy1ty1 = sp_dy1 * sp_ty1
    sp_dy2ty1 = sp_dy2 * sp_ty1
    sp_dy3ty1 = sp_dy3 * sp_ty1
    sp_dy4ty1 = sp_dy4 * sp_ty1
    sp_dy5ty1 = sp_dy5 * sp_ty1
    sp_dz1tz1 = sp_dz1 * sp_tz1
    sp_dz2tz1 = sp_dz2 * sp_tz1
    sp_dz3tz1 = sp_dz3 * sp_tz1
    sp_dz4tz1 = sp_dz4 * sp_tz1
    sp_dz5tz1 = sp_dz5 * sp_tz1

    sp_c2iv = 2.5
    sp_con43 = 4.0 / 3.0
    sp_con16 = 1.0 / 6.0

    sp_xxcon1 = sp_c3c4tx3 * sp_con43 * sp_tx3
    sp_xxcon2 = sp_c3c4tx3 * sp_tx3
    sp_xxcon3 = sp_c3c4tx3 * sp_conz1 * sp_tx3
    sp_xxcon4 = sp_c3c4tx3 * sp_con16 * sp_tx3
    sp_xxcon5 = sp_c3c4tx3 * sp_c1c5 * sp_tx3

    sp_yycon1 = sp_c3c4ty3 * sp_con43 * sp_ty3
    sp_yycon2 = sp_c3c4ty3 * sp_ty3
    sp_yycon3 = sp_c3c4ty3 * sp_conz1 * sp_ty3
    sp_yycon4 = sp_c3c4ty3 * sp_con16 * sp_ty3
    sp_yycon5 = sp_c3c4ty3 * sp_c1c5 * sp_ty3

    sp_zzcon1 = sp_c3c4tz3 * sp_con43 * sp_tz3
    sp_zzcon2 = sp_c3c4tz3 * sp_tz3
    sp_zzcon3 = sp_c3c4tz3 * sp_conz1 * sp_tz3
    sp_zzcon4 = sp_c3c4tz3 * sp_con16 * sp_tz3
    sp_zzcon5 = sp_c3c4tz3 * sp_c1c5 * sp_tz3
}

function sp_exact_rhs() -> unit {
    // zero forcing over the whole grid
    let mutable t = 0
    while t < 10140 {
        sp_forcing[t] = 0.0
        t = t + 1
    }

    // xi-direction flux differences
    let mutable k = 1
    while k <= 10 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable j = 1
        while j <= 10 {
            let eta = (j as Float) * sp_dnym1
            let mutable i = 0
            while i <= 11 {
                let xi = (i as Float) * sp_dnxm1
                sp_exact_solution(xi, eta, zeta)
                let mutable m = 1
                while m <= 5 {
                    sp_ue[(m - 1) * 13 + i] = sp_dtmp[m - 1]
                    m = m + 1
                }
                let dtpp = 1.0 / sp_dtmp[0]
                m = 2
                while m <= 5 {
                    sp_buf[(m - 1) * 13 + i] = dtpp * sp_dtmp[m - 1]
                    m = m + 1
                }
                let b2 = sp_buf[13 + i]
                let b3 = sp_buf[26 + i]
                let b4 = sp_buf[39 + i]
                sp_cuf[i] = b2 * b2
                sp_buf[i] = sp_cuf[i] + b3 * b3 + b4 * b4
                sp_q[i] = 0.5 * (b2 * sp_ue[13 + i] + b3 * sp_ue[26 + i] + b4 * sp_ue[39 + i])
                i = i + 1
            }

            i = 1
            while i <= 10 {
                let im1 = i - 1
                let ip1 = i + 1
                let o = 5 * i + 65 * j + 845 * k
                sp_forcing[o] = sp_forcing[o]
                    - sp_tx2 * (sp_ue[13 + ip1] - sp_ue[13 + im1])
                    + sp_dx1tx1 * (sp_ue[ip1] - 2.0 * sp_ue[i] + sp_ue[im1])
                sp_forcing[o + 1] = sp_forcing[o + 1] - sp_tx2 * (
                    (sp_ue[13 + ip1] * sp_buf[13 + ip1] + sp_c2 * (sp_ue[52 + ip1] - sp_q[ip1]))
                    - (sp_ue[13 + im1] * sp_buf[13 + im1] + sp_c2 * (sp_ue[52 + im1] - sp_q[im1])))
                    + sp_xxcon1 * (sp_buf[13 + ip1] - 2.0 * sp_buf[13 + i] + sp_buf[13 + im1])
                    + sp_dx2tx1 * (sp_ue[13 + ip1] - 2.0 * sp_ue[13 + i] + sp_ue[13 + im1])
                sp_forcing[o + 2] = sp_forcing[o + 2] - sp_tx2 * (
                    sp_ue[26 + ip1] * sp_buf[13 + ip1] - sp_ue[26 + im1] * sp_buf[13 + im1])
                    + sp_xxcon2 * (sp_buf[26 + ip1] - 2.0 * sp_buf[26 + i] + sp_buf[26 + im1])
                    + sp_dx3tx1 * (sp_ue[26 + ip1] - 2.0 * sp_ue[26 + i] + sp_ue[26 + im1])
                sp_forcing[o + 3] = sp_forcing[o + 3] - sp_tx2 * (
                    sp_ue[39 + ip1] * sp_buf[13 + ip1] - sp_ue[39 + im1] * sp_buf[13 + im1])
                    + sp_xxcon2 * (sp_buf[39 + ip1] - 2.0 * sp_buf[39 + i] + sp_buf[39 + im1])
                    + sp_dx4tx1 * (sp_ue[39 + ip1] - 2.0 * sp_ue[39 + i] + sp_ue[39 + im1])
                sp_forcing[o + 4] = sp_forcing[o + 4] - sp_tx2 * (
                    sp_buf[13 + ip1] * (sp_c1 * sp_ue[52 + ip1] - sp_c2 * sp_q[ip1])
                    - sp_buf[13 + im1] * (sp_c1 * sp_ue[52 + im1] - sp_c2 * sp_q[im1]))
                    + 0.5 * sp_xxcon3 * (sp_buf[ip1] - 2.0 * sp_buf[i] + sp_buf[im1])
                    + sp_xxcon4 * (sp_cuf[ip1] - 2.0 * sp_cuf[i] + sp_cuf[im1])
                    + sp_xxcon5 * (sp_buf[52 + ip1] - 2.0 * sp_buf[52 + i] + sp_buf[52 + im1])
                    + sp_dx5tx1 * (sp_ue[52 + ip1] - 2.0 * sp_ue[52 + i] + sp_ue[52 + im1])
                i = i + 1
            }

            // fourth-order dissipation
            let mutable m = 1
            while m <= 5 {
                let o1 = 5 * 1 + 65 * j + 845 * k
                sp_forcing[o1 + (m - 1)] = sp_forcing[o1 + (m - 1)] - sp_dssp
                    * (5.0 * sp_ue[(m - 1) * 13 + 1] - 4.0 * sp_ue[(m - 1) * 13 + 2] + sp_ue[(m - 1) * 13 + 3])
                let o2 = 5 * 2 + 65 * j + 845 * k
                sp_forcing[o2 + (m - 1)] = sp_forcing[o2 + (m - 1)] - sp_dssp
                    * (-4.0 * sp_ue[(m - 1) * 13 + 1] + 6.0 * sp_ue[(m - 1) * 13 + 2]
                        - 4.0 * sp_ue[(m - 1) * 13 + 3] + sp_ue[(m - 1) * 13 + 4])
                m = m + 1
            }

            m = 1
            while m <= 5 {
                let mutable i = 3
                while i <= 8 {
                    let o = 5 * i + 65 * j + 845 * k
                    sp_forcing[o + (m - 1)] = sp_forcing[o + (m - 1)] - sp_dssp
                        * (sp_ue[(m - 1) * 13 + i - 2] - 4.0 * sp_ue[(m - 1) * 13 + i - 1]
                            + 6.0 * sp_ue[(m - 1) * 13 + i] - 4.0 * sp_ue[(m - 1) * 13 + i + 1]
                            + sp_ue[(m - 1) * 13 + i + 2])
                    i = i + 1
                }
                m = m + 1
            }

            m = 1
            while m <= 5 {
                let o9 = 5 * 9 + 65 * j + 845 * k
                sp_forcing[o9 + (m - 1)] = sp_forcing[o9 + (m - 1)] - sp_dssp
                    * (sp_ue[(m - 1) * 13 + 7] - 4.0 * sp_ue[(m - 1) * 13 + 8]
                        + 6.0 * sp_ue[(m - 1) * 13 + 9] - 4.0 * sp_ue[(m - 1) * 13 + 10])
                let o10 = 5 * 10 + 65 * j + 845 * k
                sp_forcing[o10 + (m - 1)] = sp_forcing[o10 + (m - 1)] - sp_dssp
                    * (sp_ue[(m - 1) * 13 + 8] - 4.0 * sp_ue[(m - 1) * 13 + 9] + 5.0 * sp_ue[(m - 1) * 13 + 10])
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // eta-direction flux differences
    k = 1
    while k <= 10 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable i = 1
        while i <= 10 {
            let xi = (i as Float) * sp_dnxm1
            let mutable j = 0
            while j <= 11 {
                let eta = (j as Float) * sp_dnym1
                sp_exact_solution(xi, eta, zeta)
                let mutable m = 1
                while m <= 5 {
                    sp_ue[(m - 1) * 13 + j] = sp_dtmp[m - 1]
                    m = m + 1
                }
                let dtpp = 1.0 / sp_dtmp[0]
                m = 2
                while m <= 5 {
                    sp_buf[(m - 1) * 13 + j] = dtpp * sp_dtmp[m - 1]
                    m = m + 1
                }
                let b2 = sp_buf[13 + j]
                let b3 = sp_buf[26 + j]
                let b4 = sp_buf[39 + j]
                sp_cuf[j] = b3 * b3
                sp_buf[j] = sp_cuf[j] + b2 * b2 + b4 * b4
                sp_q[j] = 0.5 * (b2 * sp_ue[13 + j] + b3 * sp_ue[26 + j] + b4 * sp_ue[39 + j])
                j = j + 1
            }

            j = 1
            while j <= 10 {
                let jm1 = j - 1
                let jp1 = j + 1
                let o = 5 * i + 65 * j + 845 * k
                sp_forcing[o] = sp_forcing[o]
                    - sp_ty2 * (sp_ue[26 + jp1] - sp_ue[26 + jm1])
                    + sp_dy1ty1 * (sp_ue[jp1] - 2.0 * sp_ue[j] + sp_ue[jm1])
                sp_forcing[o + 1] = sp_forcing[o + 1] - sp_ty2 * (
                    sp_ue[13 + jp1] * sp_buf[26 + jp1] - sp_ue[13 + jm1] * sp_buf[26 + jm1])
                    + sp_yycon2 * (sp_buf[13 + jp1] - 2.0 * sp_buf[13 + j] + sp_buf[13 + jm1])
                    + sp_dy2ty1 * (sp_ue[13 + jp1] - 2.0 * sp_ue[13 + j] + sp_ue[13 + jm1])
                sp_forcing[o + 2] = sp_forcing[o + 2] - sp_ty2 * (
                    (sp_ue[26 + jp1] * sp_buf[26 + jp1] + sp_c2 * (sp_ue[52 + jp1] - sp_q[jp1]))
                    - (sp_ue[26 + jm1] * sp_buf[26 + jm1] + sp_c2 * (sp_ue[52 + jm1] - sp_q[jm1])))
                    + sp_yycon1 * (sp_buf[26 + jp1] - 2.0 * sp_buf[26 + j] + sp_buf[26 + jm1])
                    + sp_dy3ty1 * (sp_ue[26 + jp1] - 2.0 * sp_ue[26 + j] + sp_ue[26 + jm1])
                sp_forcing[o + 3] = sp_forcing[o + 3] - sp_ty2 * (
                    sp_ue[39 + jp1] * sp_buf[26 + jp1] - sp_ue[39 + jm1] * sp_buf[26 + jm1])
                    + sp_yycon2 * (sp_buf[39 + jp1] - 2.0 * sp_buf[39 + j] + sp_buf[39 + jm1])
                    + sp_dy4ty1 * (sp_ue[39 + jp1] - 2.0 * sp_ue[39 + j] + sp_ue[39 + jm1])
                sp_forcing[o + 4] = sp_forcing[o + 4] - sp_ty2 * (
                    sp_buf[26 + jp1] * (sp_c1 * sp_ue[52 + jp1] - sp_c2 * sp_q[jp1])
                    - sp_buf[26 + jm1] * (sp_c1 * sp_ue[52 + jm1] - sp_c2 * sp_q[jm1]))
                    + 0.5 * sp_yycon3 * (sp_buf[jp1] - 2.0 * sp_buf[j] + sp_buf[jm1])
                    + sp_yycon4 * (sp_cuf[jp1] - 2.0 * sp_cuf[j] + sp_cuf[jm1])
                    + sp_yycon5 * (sp_buf[52 + jp1] - 2.0 * sp_buf[52 + j] + sp_buf[52 + jm1])
                    + sp_dy5ty1 * (sp_ue[52 + jp1] - 2.0 * sp_ue[52 + j] + sp_ue[52 + jm1])
                j = j + 1
            }

            let mutable m = 1
            while m <= 5 {
                let o1 = 5 * i + 65 * 1 + 845 * k
                sp_forcing[o1 + (m - 1)] = sp_forcing[o1 + (m - 1)] - sp_dssp
                    * (5.0 * sp_ue[(m - 1) * 13 + 1] - 4.0 * sp_ue[(m - 1) * 13 + 2] + sp_ue[(m - 1) * 13 + 3])
                let o2 = 5 * i + 65 * 2 + 845 * k
                sp_forcing[o2 + (m - 1)] = sp_forcing[o2 + (m - 1)] - sp_dssp
                    * (-4.0 * sp_ue[(m - 1) * 13 + 1] + 6.0 * sp_ue[(m - 1) * 13 + 2]
                        - 4.0 * sp_ue[(m - 1) * 13 + 3] + sp_ue[(m - 1) * 13 + 4])
                m = m + 1
            }

            m = 1
            while m <= 5 {
                let mutable j = 3
                while j <= 8 {
                    let o = 5 * i + 65 * j + 845 * k
                    sp_forcing[o + (m - 1)] = sp_forcing[o + (m - 1)] - sp_dssp
                        * (sp_ue[(m - 1) * 13 + j - 2] - 4.0 * sp_ue[(m - 1) * 13 + j - 1]
                            + 6.0 * sp_ue[(m - 1) * 13 + j] - 4.0 * sp_ue[(m - 1) * 13 + j + 1]
                            + sp_ue[(m - 1) * 13 + j + 2])
                    j = j + 1
                }
                m = m + 1
            }

            m = 1
            while m <= 5 {
                let o9 = 5 * i + 65 * 9 + 845 * k
                sp_forcing[o9 + (m - 1)] = sp_forcing[o9 + (m - 1)] - sp_dssp
                    * (sp_ue[(m - 1) * 13 + 7] - 4.0 * sp_ue[(m - 1) * 13 + 8]
                        + 6.0 * sp_ue[(m - 1) * 13 + 9] - 4.0 * sp_ue[(m - 1) * 13 + 10])
                let o10 = 5 * i + 65 * 10 + 845 * k
                sp_forcing[o10 + (m - 1)] = sp_forcing[o10 + (m - 1)] - sp_dssp
                    * (sp_ue[(m - 1) * 13 + 8] - 4.0 * sp_ue[(m - 1) * 13 + 9] + 5.0 * sp_ue[(m - 1) * 13 + 10])
                m = m + 1
            }
            i = i + 1
        }
        k = k + 1
    }

    // zeta-direction flux differences
    let mutable j = 1
    while j <= 10 {
        let eta = (j as Float) * sp_dnym1
        let mutable i = 1
        while i <= 10 {
            let xi = (i as Float) * sp_dnxm1
            let mutable k = 0
            while k <= 11 {
                let zeta = (k as Float) * sp_dnzm1
                sp_exact_solution(xi, eta, zeta)
                let mutable m = 1
                while m <= 5 {
                    sp_ue[(m - 1) * 13 + k] = sp_dtmp[m - 1]
                    m = m + 1
                }
                let dtpp = 1.0 / sp_dtmp[0]
                m = 2
                while m <= 5 {
                    sp_buf[(m - 1) * 13 + k] = dtpp * sp_dtmp[m - 1]
                    m = m + 1
                }
                let b2 = sp_buf[13 + k]
                let b3 = sp_buf[26 + k]
                let b4 = sp_buf[39 + k]
                sp_cuf[k] = b4 * b4
                sp_buf[k] = sp_cuf[k] + b2 * b2 + b3 * b3
                sp_q[k] = 0.5 * (b2 * sp_ue[13 + k] + b3 * sp_ue[26 + k] + b4 * sp_ue[39 + k])
                k = k + 1
            }

            k = 1
            while k <= 10 {
                let km1 = k - 1
                let kp1 = k + 1
                let o = 5 * i + 65 * j + 845 * k
                sp_forcing[o] = sp_forcing[o]
                    - sp_tz2 * (sp_ue[39 + kp1] - sp_ue[39 + km1])
                    + sp_dz1tz1 * (sp_ue[kp1] - 2.0 * sp_ue[k] + sp_ue[km1])
                sp_forcing[o + 1] = sp_forcing[o + 1] - sp_tz2 * (
                    sp_ue[13 + kp1] * sp_buf[39 + kp1] - sp_ue[13 + km1] * sp_buf[39 + km1])
                    + sp_zzcon2 * (sp_buf[13 + kp1] - 2.0 * sp_buf[13 + k] + sp_buf[13 + km1])
                    + sp_dz2tz1 * (sp_ue[13 + kp1] - 2.0 * sp_ue[13 + k] + sp_ue[13 + km1])
                sp_forcing[o + 2] = sp_forcing[o + 2] - sp_tz2 * (
                    sp_ue[26 + kp1] * sp_buf[39 + kp1] - sp_ue[26 + km1] * sp_buf[39 + km1])
                    + sp_zzcon2 * (sp_buf[26 + kp1] - 2.0 * sp_buf[26 + k] + sp_buf[26 + km1])
                    + sp_dz3tz1 * (sp_ue[26 + kp1] - 2.0 * sp_ue[26 + k] + sp_ue[26 + km1])
                sp_forcing[o + 3] = sp_forcing[o + 3] - sp_tz2 * (
                    (sp_ue[39 + kp1] * sp_buf[39 + kp1] + sp_c2 * (sp_ue[52 + kp1] - sp_q[kp1]))
                    - (sp_ue[39 + km1] * sp_buf[39 + km1] + sp_c2 * (sp_ue[52 + km1] - sp_q[km1])))
                    + sp_zzcon1 * (sp_buf[39 + kp1] - 2.0 * sp_buf[39 + k] + sp_buf[39 + km1])
                    + sp_dz4tz1 * (sp_ue[39 + kp1] - 2.0 * sp_ue[39 + k] + sp_ue[39 + km1])
                sp_forcing[o + 4] = sp_forcing[o + 4] - sp_tz2 * (
                    sp_buf[39 + kp1] * (sp_c1 * sp_ue[52 + kp1] - sp_c2 * sp_q[kp1])
                    - sp_buf[39 + km1] * (sp_c1 * sp_ue[52 + km1] - sp_c2 * sp_q[km1]))
                    + 0.5 * sp_zzcon3 * (sp_buf[kp1] - 2.0 * sp_buf[k] + sp_buf[km1])
                    + sp_zzcon4 * (sp_cuf[kp1] - 2.0 * sp_cuf[k] + sp_cuf[km1])
                    + sp_zzcon5 * (sp_buf[52 + kp1] - 2.0 * sp_buf[52 + k] + sp_buf[52 + km1])
                    + sp_dz5tz1 * (sp_ue[52 + kp1] - 2.0 * sp_ue[52 + k] + sp_ue[52 + km1])
                k = k + 1
            }

            let mutable m = 1
            while m <= 5 {
                let o1 = 5 * i + 65 * j + 845 * 1
                sp_forcing[o1 + (m - 1)] = sp_forcing[o1 + (m - 1)] - sp_dssp
                    * (5.0 * sp_ue[(m - 1) * 13 + 1] - 4.0 * sp_ue[(m - 1) * 13 + 2] + sp_ue[(m - 1) * 13 + 3])
                let o2 = 5 * i + 65 * j + 845 * 2
                sp_forcing[o2 + (m - 1)] = sp_forcing[o2 + (m - 1)] - sp_dssp
                    * (-4.0 * sp_ue[(m - 1) * 13 + 1] + 6.0 * sp_ue[(m - 1) * 13 + 2]
                        - 4.0 * sp_ue[(m - 1) * 13 + 3] + sp_ue[(m - 1) * 13 + 4])
                m = m + 1
            }

            m = 1
            while m <= 5 {
                let mutable k = 3
                while k <= 8 {
                    let o = 5 * i + 65 * j + 845 * k
                    sp_forcing[o + (m - 1)] = sp_forcing[o + (m - 1)] - sp_dssp
                        * (sp_ue[(m - 1) * 13 + k - 2] - 4.0 * sp_ue[(m - 1) * 13 + k - 1]
                            + 6.0 * sp_ue[(m - 1) * 13 + k] - 4.0 * sp_ue[(m - 1) * 13 + k + 1]
                            + sp_ue[(m - 1) * 13 + k + 2])
                    k = k + 1
                }
                m = m + 1
            }

            m = 1
            while m <= 5 {
                let o9 = 5 * i + 65 * j + 845 * 9
                sp_forcing[o9 + (m - 1)] = sp_forcing[o9 + (m - 1)] - sp_dssp
                    * (sp_ue[(m - 1) * 13 + 7] - 4.0 * sp_ue[(m - 1) * 13 + 8]
                        + 6.0 * sp_ue[(m - 1) * 13 + 9] - 4.0 * sp_ue[(m - 1) * 13 + 10])
                let o10 = 5 * i + 65 * j + 845 * 10
                sp_forcing[o10 + (m - 1)] = sp_forcing[o10 + (m - 1)] - sp_dssp
                    * (sp_ue[(m - 1) * 13 + 8] - 4.0 * sp_ue[(m - 1) * 13 + 9] + 5.0 * sp_ue[(m - 1) * 13 + 10])
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }

    // change the sign of the forcing function
    k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let mutable m = 0
                while m < 5 {
                    sp_forcing[o + m] = -1.0 * sp_forcing[o + m]
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_initialize() -> unit {
    // start with a nonzero density everywhere
    let mutable k = 0
    while k <= 11 {
        let mutable j = 0
        while j <= 11 {
            let mutable i = 0
            while i <= 11 {
                let o = 5 * i + 65 * j + 845 * k
                sp_u[o] = 1.0
                sp_u[o + 1] = 0.0
                sp_u[o + 2] = 0.0
                sp_u[o + 3] = 0.0
                sp_u[o + 4] = 1.0
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // interpolated values everywhere on the grid
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable j = 0
        while j <= 11 {
            let eta = (j as Float) * sp_dnym1
            let mutable i = 0
            while i <= 11 {
                let xi = (i as Float) * sp_dnxm1
                let mutable ix = 1
                while ix <= 2 {
                    let pxi = ((ix - 1) as Float)
                    sp_exact_solution(pxi, eta, zeta)
                    let mutable m = 1
                    while m <= 5 {
                        sp_pface[(m - 1) + 15 * (ix - 1)] = sp_dtmp[m - 1]
                        m = m + 1
                    }
                    ix = ix + 1
                }
                let mutable iy = 1
                while iy <= 2 {
                    let peta = ((iy - 1) as Float)
                    sp_exact_solution(xi, peta, zeta)
                    let mutable m = 1
                    while m <= 5 {
                        sp_pface[(m - 1) + 5 + 15 * (iy - 1)] = sp_dtmp[m - 1]
                        m = m + 1
                    }
                    iy = iy + 1
                }
                let mutable iz = 1
                while iz <= 2 {
                    let pzeta = ((iz - 1) as Float)
                    sp_exact_solution(xi, eta, pzeta)
                    let mutable m = 1
                    while m <= 5 {
                        sp_pface[(m - 1) + 10 + 15 * (iz - 1)] = sp_dtmp[m - 1]
                        m = m + 1
                    }
                    iz = iz + 1
                }
                let o = 5 * i + 65 * j + 845 * k
                let mutable m = 1
                while m <= 5 {
                    let b = m - 1
                    let pxi = xi * sp_pface[b + 15] + (1.0 - xi) * sp_pface[b]
                    let peta = eta * sp_pface[b + 5 + 15] + (1.0 - eta) * sp_pface[b + 5]
                    let pzeta = zeta * sp_pface[b + 10 + 15] + (1.0 - zeta) * sp_pface[b + 10]
                    sp_u[o + b] = pxi + peta + pzeta
                        - pxi * peta - pxi * pzeta - peta * pzeta
                        + pxi * peta * pzeta
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // exact values on the six faces
    // west face (i = 0)
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable j = 0
        while j <= 11 {
            let eta = (j as Float) * sp_dnym1
            sp_exact_solution(0.0, eta, zeta)
            let o = 65 * j + 845 * k
            let mutable m = 0
            while m < 5 {
                sp_u[o + m] = sp_dtmp[m]
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }
    // east face (i = 11)
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable j = 0
        while j <= 11 {
            let eta = (j as Float) * sp_dnym1
            sp_exact_solution(1.0, eta, zeta)
            let o = 5 * 11 + 65 * j + 845 * k
            let mutable m = 0
            while m < 5 {
                sp_u[o + m] = sp_dtmp[m]
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }
    // south face (j = 0)
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable i = 0
        while i <= 11 {
            let xi = (i as Float) * sp_dnxm1
            sp_exact_solution(xi, 0.0, zeta)
            let o = 5 * i + 845 * k
            let mutable m = 0
            while m < 5 {
                sp_u[o + m] = sp_dtmp[m]
                m = m + 1
            }
            i = i + 1
        }
        k = k + 1
    }
    // north face (j = 11)
    k = 0
    while k <= 11 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable i = 0
        while i <= 11 {
            let xi = (i as Float) * sp_dnxm1
            sp_exact_solution(xi, 1.0, zeta)
            let o = 5 * i + 65 * 11 + 845 * k
            let mutable m = 0
            while m < 5 {
                sp_u[o + m] = sp_dtmp[m]
                m = m + 1
            }
            i = i + 1
        }
        k = k + 1
    }
    // bottom face (k = 0)
    let mutable j = 0
    while j <= 11 {
        let eta = (j as Float) * sp_dnym1
        let mutable i = 0
        while i <= 11 {
            let xi = (i as Float) * sp_dnxm1
            sp_exact_solution(xi, eta, 0.0)
            let o = 5 * i + 65 * j
            let mutable m = 0
            while m < 5 {
                sp_u[o + m] = sp_dtmp[m]
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }
    // top face (k = 11)
    j = 0
    while j <= 11 {
        let eta = (j as Float) * sp_dnym1
        let mutable i = 0
        while i <= 11 {
            let xi = (i as Float) * sp_dnxm1
            sp_exact_solution(xi, eta, 1.0)
            let o = 5 * i + 65 * j + 845 * 11
            let mutable m = 0
            while m < 5 {
                sp_u[o + m] = sp_dtmp[m]
                m = m + 1
            }
            i = i + 1
        }
        j = j + 1
    }
}

function sp_compute_rhs() -> unit {
    // reciprocal density, kinetic energy, speed of sound
    let mutable k = 0
    while k <= 11 {
        let mutable j = 0
        while j <= 11 {
            let so = 13 * j + 169 * k
            let mutable i = 0
            while i <= 11 {
                let uo = 5 * i + 65 * j + 845 * k
                let rho_inv = 1.0 / sp_u[uo]
                sp_rho_i[so + i] = rho_inv
                sp_us[so + i] = sp_u[uo + 1] * rho_inv
                sp_vs[so + i] = sp_u[uo + 2] * rho_inv
                sp_ws[so + i] = sp_u[uo + 3] * rho_inv
                let sq = 0.5 * (sp_u[uo + 1] * sp_u[uo + 1]
                    + sp_u[uo + 2] * sp_u[uo + 2]
                    + sp_u[uo + 3] * sp_u[uo + 3]) * rho_inv
                sp_square[so + i] = sq
                sp_qs[so + i] = sq * rho_inv
                let aux = sp_c1c2 * rho_inv * (sp_u[uo + 4] - sq)
                sp_speed[so + i] = sqrt(aux)
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // copy the exact forcing term onto the right hand side
    let mutable t = 0
    while t < 10140 {
        sp_rhs[t] = sp_forcing[t]
        t = t + 1
    }

    // xi-direction fluxes
    k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let uijk = sp_us[so + i]
                let up1 = sp_us[so + i + 1]
                let um1 = sp_us[so + i - 1]
                sp_rhs[o] = sp_rhs[o] + sp_dx1tx1
                    * (sp_u[o + 5] - 2.0 * sp_u[o] + sp_u[o - 5])
                    - sp_tx2 * (sp_u[o + 6] - sp_u[o - 4])
                sp_rhs[o + 1] = sp_rhs[o + 1] + sp_dx2tx1
                    * (sp_u[o + 6] - 2.0 * sp_u[o + 1] + sp_u[o - 4])
                    + sp_xxcon2 * sp_con43 * (up1 - 2.0 * uijk + um1)
                    - sp_tx2 * (sp_u[o + 6] * up1 - sp_u[o - 4] * um1
                        + (sp_u[o + 9] - sp_square[so + i + 1]
                            - sp_u[o - 1] + sp_square[so + i - 1]) * sp_c2)
                sp_rhs[o + 2] = sp_rhs[o + 2] + sp_dx3tx1
                    * (sp_u[o + 7] - 2.0 * sp_u[o + 2] + sp_u[o - 3])
                    + sp_xxcon2 * (sp_vs[so + i + 1] - 2.0 * sp_vs[so + i] + sp_vs[so + i - 1])
                    - sp_tx2 * (sp_u[o + 7] * up1 - sp_u[o - 3] * um1)
                sp_rhs[o + 3] = sp_rhs[o + 3] + sp_dx4tx1
                    * (sp_u[o + 8] - 2.0 * sp_u[o + 3] + sp_u[o - 2])
                    + sp_xxcon2 * (sp_ws[so + i + 1] - 2.0 * sp_ws[so + i] + sp_ws[so + i - 1])
                    - sp_tx2 * (sp_u[o + 8] * up1 - sp_u[o - 2] * um1)
                sp_rhs[o + 4] = sp_rhs[o + 4] + sp_dx5tx1
                    * (sp_u[o + 9] - 2.0 * sp_u[o + 4] + sp_u[o - 1])
                    + sp_xxcon3 * (sp_qs[so + i + 1] - 2.0 * sp_qs[so + i] + sp_qs[so + i - 1])
                    + sp_xxcon4 * (up1 * up1 - 2.0 * uijk * uijk + um1 * um1)
                    + sp_xxcon5 * (sp_u[o + 9] * sp_rho_i[so + i + 1]
                        - 2.0 * sp_u[o + 4] * sp_rho_i[so + i]
                        + sp_u[o - 1] * sp_rho_i[so + i - 1])
                    - sp_tx2 * ((sp_c1 * sp_u[o + 9] - sp_c2 * sp_square[so + i + 1]) * up1
                        - (sp_c1 * sp_u[o - 1] - sp_c2 * sp_square[so + i - 1]) * um1)
                i = i + 1
            }

            // fourth-order xi-direction dissipation
            let o0 = 65 * j + 845 * k
            let mutable m = 0
            while m < 5 {
                sp_rhs[o0 + 5 + m] = sp_rhs[o0 + 5 + m] - sp_dssp
                    * (5.0 * sp_u[o0 + 5 + m] - 4.0 * sp_u[o0 + 10 + m] + sp_u[o0 + 15 + m])
                sp_rhs[o0 + 10 + m] = sp_rhs[o0 + 10 + m] - sp_dssp
                    * (-4.0 * sp_u[o0 + 5 + m] + 6.0 * sp_u[o0 + 10 + m]
                        - 4.0 * sp_u[o0 + 15 + m] + sp_u[o0 + 20 + m])
                m = m + 1
            }
            i = 3
            while i <= 8 {
                m = 0
                while m < 5 {
                    let o = o0 + 5 * i + m
                    sp_rhs[o] = sp_rhs[o] - sp_dssp
                        * (sp_u[o - 10] - 4.0 * sp_u[o - 5] + 6.0 * sp_u[o]
                            - 4.0 * sp_u[o + 5] + sp_u[o + 10])
                    m = m + 1
                }
                i = i + 1
            }
            m = 0
            while m < 5 {
                sp_rhs[o0 + 45 + m] = sp_rhs[o0 + 45 + m] - sp_dssp
                    * (sp_u[o0 + 35 + m] - 4.0 * sp_u[o0 + 40 + m]
                        + 6.0 * sp_u[o0 + 45 + m] - 4.0 * sp_u[o0 + 50 + m])
                sp_rhs[o0 + 50 + m] = sp_rhs[o0 + 50 + m] - sp_dssp
                    * (sp_u[o0 + 40 + m] - 4.0 * sp_u[o0 + 45 + m] + 5.0 * sp_u[o0 + 50 + m])
                m = m + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // eta-direction fluxes
    k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let vijk = sp_vs[so + i]
                let vp1 = sp_vs[so + 13 + i]
                let vm1 = sp_vs[so - 13 + i]
                sp_rhs[o] = sp_rhs[o] + sp_dy1ty1
                    * (sp_u[o + 65] - 2.0 * sp_u[o] + sp_u[o - 65])
                    - sp_ty2 * (sp_u[o + 67] - sp_u[o - 63])
                sp_rhs[o + 1] = sp_rhs[o + 1] + sp_dy2ty1
                    * (sp_u[o + 66] - 2.0 * sp_u[o + 1] + sp_u[o - 64])
                    + sp_yycon2 * (sp_us[so + 13 + i] - 2.0 * sp_us[so + i] + sp_us[so - 13 + i])
                    - sp_ty2 * (sp_u[o + 66] * vp1 - sp_u[o - 64] * vm1)
                sp_rhs[o + 2] = sp_rhs[o + 2] + sp_dy3ty1
                    * (sp_u[o + 67] - 2.0 * sp_u[o + 2] + sp_u[o - 63])
                    + sp_yycon2 * sp_con43 * (vp1 - 2.0 * vijk + vm1)
                    - sp_ty2 * (sp_u[o + 67] * vp1 - sp_u[o - 63] * vm1
                        + (sp_u[o + 69] - sp_square[so + 13 + i]
                            - sp_u[o - 61] + sp_square[so - 13 + i]) * sp_c2)
                sp_rhs[o + 3] = sp_rhs[o + 3] + sp_dy4ty1
                    * (sp_u[o + 68] - 2.0 * sp_u[o + 3] + sp_u[o - 62])
                    + sp_yycon2 * (sp_ws[so + 13 + i] - 2.0 * sp_ws[so + i] + sp_ws[so - 13 + i])
                    - sp_ty2 * (sp_u[o + 68] * vp1 - sp_u[o - 62] * vm1)
                sp_rhs[o + 4] = sp_rhs[o + 4] + sp_dy5ty1
                    * (sp_u[o + 69] - 2.0 * sp_u[o + 4] + sp_u[o - 61])
                    + sp_yycon3 * (sp_qs[so + 13 + i] - 2.0 * sp_qs[so + i] + sp_qs[so - 13 + i])
                    + sp_yycon4 * (vp1 * vp1 - 2.0 * vijk * vijk + vm1 * vm1)
                    + sp_yycon5 * (sp_u[o + 69] * sp_rho_i[so + 13 + i]
                        - 2.0 * sp_u[o + 4] * sp_rho_i[so + i]
                        + sp_u[o - 61] * sp_rho_i[so - 13 + i])
                    - sp_ty2 * ((sp_c1 * sp_u[o + 69] - sp_c2 * sp_square[so + 13 + i]) * vp1
                        - (sp_c1 * sp_u[o - 61] - sp_c2 * sp_square[so - 13 + i]) * vm1)
                i = i + 1
            }
            j = j + 1
        }

        // fourth-order eta-direction dissipation
        // j = 1 and j = 2 rows
        let o0 = 845 * k
        let mutable m = 0
        while m < 5 {
            let mutable i = 1
            while i <= 10 {
                let o = o0 + 5 * i + 65 + m
                sp_rhs[o] = sp_rhs[o] - sp_dssp
                    * (5.0 * sp_u[o] - 4.0 * sp_u[o + 65] + sp_u[o + 130])
                let o2 = o + 65
                sp_rhs[o2] = sp_rhs[o2] - sp_dssp
                    * (-4.0 * sp_u[o] + 6.0 * sp_u[o + 65] - 4.0 * sp_u[o + 130] + sp_u[o + 195])
                i = i + 1
            }
            m = m + 1
        }
        m = 0
        while m < 5 {
            let mutable i = 1
            while i <= 10 {
                let mutable j = 3
                while j <= 8 {
                    let o = o0 + 5 * i + 65 * j + m
                    sp_rhs[o] = sp_rhs[o] - sp_dssp
                        * (sp_u[o - 130] - 4.0 * sp_u[o - 65] + 6.0 * sp_u[o]
                            - 4.0 * sp_u[o + 65] + sp_u[o + 130])
                    j = j + 1
                }
                i = i + 1
            }
            m = m + 1
        }
        m = 0
        while m < 5 {
            let mutable i = 1
            while i <= 10 {
                let o9 = o0 + 5 * i + 65 * 9 + m
                sp_rhs[o9] = sp_rhs[o9] - sp_dssp
                    * (sp_u[o9 - 130] - 4.0 * sp_u[o9 - 65] + 6.0 * sp_u[o9] - 4.0 * sp_u[o9 + 65])
                let o10 = o9 + 65
                sp_rhs[o10] = sp_rhs[o10] - sp_dssp
                    * (sp_u[o10 - 130] - 4.0 * sp_u[o10 - 65] + 5.0 * sp_u[o10])
                i = i + 1
            }
            m = m + 1
        }
        k = k + 1
    }

    // zeta-direction fluxes
    k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let wijk = sp_ws[so + i]
                let wp1 = sp_ws[so + 169 + i]
                let wm1 = sp_ws[so - 169 + i]
                sp_rhs[o] = sp_rhs[o] + sp_dz1tz1
                    * (sp_u[o + 845] - 2.0 * sp_u[o] + sp_u[o - 845])
                    - sp_tz2 * (sp_u[o + 848] - sp_u[o - 842])
                sp_rhs[o + 1] = sp_rhs[o + 1] + sp_dz2tz1
                    * (sp_u[o + 846] - 2.0 * sp_u[o + 1] + sp_u[o - 844])
                    + sp_zzcon2 * (sp_us[so + 169 + i] - 2.0 * sp_us[so + i] + sp_us[so - 169 + i])
                    - sp_tz2 * (sp_u[o + 846] * wp1 - sp_u[o - 844] * wm1)
                sp_rhs[o + 2] = sp_rhs[o + 2] + sp_dz3tz1
                    * (sp_u[o + 847] - 2.0 * sp_u[o + 2] + sp_u[o - 843])
                    + sp_zzcon2 * (sp_vs[so + 169 + i] - 2.0 * sp_vs[so + i] + sp_vs[so - 169 + i])
                    - sp_tz2 * (sp_u[o + 847] * wp1 - sp_u[o - 843] * wm1)
                sp_rhs[o + 3] = sp_rhs[o + 3] + sp_dz4tz1
                    * (sp_u[o + 848] - 2.0 * sp_u[o + 3] + sp_u[o - 842])
                    + sp_zzcon2 * sp_con43 * (wp1 - 2.0 * wijk + wm1)
                    - sp_tz2 * (sp_u[o + 848] * wp1 - sp_u[o - 842] * wm1
                        + (sp_u[o + 849] - sp_square[so + 169 + i]
                            - sp_u[o - 841] + sp_square[so - 169 + i]) * sp_c2)
                sp_rhs[o + 4] = sp_rhs[o + 4] + sp_dz5tz1
                    * (sp_u[o + 849] - 2.0 * sp_u[o + 4] + sp_u[o - 841])
                    + sp_zzcon3 * (sp_qs[so + 169 + i] - 2.0 * sp_qs[so + i] + sp_qs[so - 169 + i])
                    + sp_zzcon4 * (wp1 * wp1 - 2.0 * wijk * wijk + wm1 * wm1)
                    + sp_zzcon5 * (sp_u[o + 849] * sp_rho_i[so + 169 + i]
                        - 2.0 * sp_u[o + 4] * sp_rho_i[so + i]
                        + sp_u[o - 841] * sp_rho_i[so - 169 + i])
                    - sp_tz2 * ((sp_c1 * sp_u[o + 849] - sp_c2 * sp_square[so + 169 + i]) * wp1
                        - (sp_c1 * sp_u[o - 841] - sp_c2 * sp_square[so - 169 + i]) * wm1)
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }

    // fourth-order zeta-direction dissipation
    let mutable m = 0
    while m < 5 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + m
                sp_rhs[o + 845] = sp_rhs[o + 845] - sp_dssp
                    * (5.0 * sp_u[o + 845] - 4.0 * sp_u[o + 1690] + sp_u[o + 2535])
                sp_rhs[o + 1690] = sp_rhs[o + 1690] - sp_dssp
                    * (-4.0 * sp_u[o + 845] + 6.0 * sp_u[o + 1690]
                        - 4.0 * sp_u[o + 2535] + sp_u[o + 3380])
                i = i + 1
            }
            j = j + 1
        }
        m = m + 1
    }
    m = 0
    while m < 5 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let mutable k = 3
                while k <= 8 {
                    let o = 5 * i + 65 * j + 845 * k + m
                    sp_rhs[o] = sp_rhs[o] - sp_dssp
                        * (sp_u[o - 1690] - 4.0 * sp_u[o - 845] + 6.0 * sp_u[o]
                            - 4.0 * sp_u[o + 845] + sp_u[o + 1690])
                    k = k + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        m = m + 1
    }
    m = 0
    while m < 5 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o9 = 5 * i + 65 * j + 845 * 9 + m
                sp_rhs[o9] = sp_rhs[o9] - sp_dssp
                    * (sp_u[o9 - 1690] - 4.0 * sp_u[o9 - 845] + 6.0 * sp_u[o9] - 4.0 * sp_u[o9 + 845])
                let o10 = o9 + 845
                sp_rhs[o10] = sp_rhs[o10] - sp_dssp
                    * (sp_u[o10 - 1690] - 4.0 * sp_u[o10 - 845] + 5.0 * sp_u[o10])
                i = i + 1
            }
            j = j + 1
        }
        m = m + 1
    }

    // multiply the rhs by dt on the interior
    k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let mutable mm = 0
                while mm < 5 {
                    sp_rhs[o + mm] = sp_rhs[o + mm] * sp_dt
                    mm = mm + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_txinvr() -> unit {
    let mutable k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let ru1 = sp_rho_i[so + i]
                let uu = sp_us[so + i]
                let vv = sp_vs[so + i]
                let ww = sp_ws[so + i]
                let ac = sp_speed[so + i]
                let ac2inv = ac * ac

                let r1 = sp_rhs[o]
                let r2 = sp_rhs[o + 1]
                let r3 = sp_rhs[o + 2]
                let r4 = sp_rhs[o + 3]
                let r5 = sp_rhs[o + 4]

                let t1 = sp_c2 / ac2inv * (sp_qs[so + i] * r1 - uu * r2
                    - vv * r3 - ww * r4 + r5)
                let t2 = sp_bt * ru1 * (uu * r1 - r2)
                let t3 = (sp_bt * ru1 * ac) * t1

                sp_rhs[o] = r1 - t1
                sp_rhs[o + 1] = -ru1 * (ww * r1 - r4)
                sp_rhs[o + 2] = ru1 * (vv * r1 - r3)
                sp_rhs[o + 3] = -t2 + t3
                sp_rhs[o + 4] = t2 + t3
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_ninvr() -> unit {
    let mutable k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let r1 = sp_rhs[o]
                let r2 = sp_rhs[o + 1]
                let r3 = sp_rhs[o + 2]
                let r4 = sp_rhs[o + 3]
                let r5 = sp_rhs[o + 4]

                let t1 = sp_bt * r3
                let t2 = 0.5 * (r4 + r5)

                sp_rhs[o] = -r2
                sp_rhs[o + 1] = r1
                sp_rhs[o + 2] = sp_bt * (r4 - r5)
                sp_rhs[o + 3] = -t1 + t2
                sp_rhs[o + 4] = t1 + t2
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_pinvr() -> unit {
    let mutable k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let r1 = sp_rhs[o]
                let r2 = sp_rhs[o + 1]
                let r3 = sp_rhs[o + 2]
                let r4 = sp_rhs[o + 3]
                let r5 = sp_rhs[o + 4]

                let t1 = sp_bt * r1
                let t2 = 0.5 * (r4 + r5)

                sp_rhs[o] = sp_bt * (r4 - r5)
                sp_rhs[o + 1] = -r3
                sp_rhs[o + 2] = r2
                sp_rhs[o + 3] = -t1 + t2
                sp_rhs[o + 4] = t1 + t2
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_tzetar() -> unit {
    let mutable k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let xvel = sp_us[so + i]
                let yvel = sp_vs[so + i]
                let zvel = sp_ws[so + i]
                let ac = sp_speed[so + i]
                let ac2u = ac * ac

                let r1 = sp_rhs[o]
                let r2 = sp_rhs[o + 1]
                let r3 = sp_rhs[o + 2]
                let r4 = sp_rhs[o + 3]
                let r5 = sp_rhs[o + 4]

                let uzik1 = sp_u[o]
                let btuz = sp_bt * uzik1

                let t1 = btuz / ac * (r4 + r5)
                let t2 = r3 + t1
                let t3 = btuz * (r4 - r5)

                sp_rhs[o] = t2
                sp_rhs[o + 1] = -uzik1 * r2 + xvel * t2
                sp_rhs[o + 2] = uzik1 * r1 + yvel * t2
                sp_rhs[o + 3] = zvel * t2 + t3
                sp_rhs[o + 4] = uzik1 * (-xvel * r2 + yvel * r1)
                    + sp_qs[so + i] * t2 + sp_c2iv * ac2u * t1 + zvel * t3
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_x_solve() -> unit {
    let mutable k = 1
    while k <= 10 {
        sp_lhsinit(11, 10)

        // lhs for the u-eigenvalue
        let mutable j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 0
            while i <= 11 {
                let ru1 = sp_c3c4 * sp_rho_i[so + i]
                sp_cv[i] = sp_us[so + i]
                sp_rhon[i] = sp_max4(sp_dx2 + sp_con43 * ru1,
                    sp_dx5 + sp_c1c5 * ru1,
                    sp_dxmax + ru1,
                    sp_dx1)
                i = i + 1
            }
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                sp_lhs[lo] = 0.0
                sp_lhs[lo + 1] = -sp_dttx2 * sp_cv[i - 1] - sp_dttx1 * sp_rhon[i - 1]
                sp_lhs[lo + 2] = 1.0 + sp_c2dttx1 * sp_rhon[i]
                sp_lhs[lo + 3] = sp_dttx2 * sp_cv[i + 1] - sp_dttx1 * sp_rhon[i + 1]
                sp_lhs[lo + 4] = 0.0
                i = i + 1
            }
            j = j + 1
        }

        // fourth-order dissipation
        j = 1
        while j <= 10 {
            let l1 = 5 + 65 * j
            sp_lhs[l1 + 2] = sp_lhs[l1 + 2] + sp_comz5
            sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_comz4
            sp_lhs[l1 + 4] = sp_lhs[l1 + 4] + sp_comz1
            let l2 = 10 + 65 * j
            sp_lhs[l2 + 1] = sp_lhs[l2 + 1] - sp_comz4
            sp_lhs[l2 + 2] = sp_lhs[l2 + 2] + sp_comz6
            sp_lhs[l2 + 3] = sp_lhs[l2 + 3] - sp_comz4
            sp_lhs[l2 + 4] = sp_lhs[l2 + 4] + sp_comz1
            j = j + 1
        }
        j = 1
        while j <= 10 {
            let mutable i = 3
            while i <= 8 {
                let lo = 5 * i + 65 * j
                sp_lhs[lo] = sp_lhs[lo] + sp_comz1
                sp_lhs[lo + 1] = sp_lhs[lo + 1] - sp_comz4
                sp_lhs[lo + 2] = sp_lhs[lo + 2] + sp_comz6
                sp_lhs[lo + 3] = sp_lhs[lo + 3] - sp_comz4
                sp_lhs[lo + 4] = sp_lhs[lo + 4] + sp_comz1
                i = i + 1
            }
            j = j + 1
        }
        j = 1
        while j <= 10 {
            let l9 = 45 + 65 * j
            sp_lhs[l9] = sp_lhs[l9] + sp_comz1
            sp_lhs[l9 + 1] = sp_lhs[l9 + 1] - sp_comz4
            sp_lhs[l9 + 2] = sp_lhs[l9 + 2] + sp_comz6
            sp_lhs[l9 + 3] = sp_lhs[l9 + 3] - sp_comz4
            let l10 = 50 + 65 * j
            sp_lhs[l10] = sp_lhs[l10] + sp_comz1
            sp_lhs[l10 + 1] = sp_lhs[l10 + 1] - sp_comz4
            sp_lhs[l10 + 2] = sp_lhs[l10 + 2] + sp_comz5
            j = j + 1
        }

        // (u+c) and (u-c) factors
        j = 1
        while j <= 10 {
            let so = 13 * j + 169 * k
            let mutable i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                sp_lhsp[lo] = sp_lhs[lo]
                sp_lhsp[lo + 1] = sp_lhs[lo + 1] - sp_dttx2 * sp_speed[so + i - 1]
                sp_lhsp[lo + 2] = sp_lhs[lo + 2]
                sp_lhsp[lo + 3] = sp_lhs[lo + 3] + sp_dttx2 * sp_speed[so + i + 1]
                sp_lhsp[lo + 4] = sp_lhs[lo + 4]
                sp_lhsm[lo] = sp_lhs[lo]
                sp_lhsm[lo + 1] = sp_lhs[lo + 1] + sp_dttx2 * sp_speed[so + i - 1]
                sp_lhsm[lo + 2] = sp_lhs[lo + 2]
                sp_lhsm[lo + 3] = sp_lhs[lo + 3] - sp_dttx2 * sp_speed[so + i + 1]
                sp_lhsm[lo + 4] = sp_lhs[lo + 4]
                i = i + 1
            }
            j = j + 1
        }

        // forward elimination: first three factors
        j = 1
        while j <= 10 {
            let mutable i = 0
            while i <= 9 {
                let i1 = i + 1
                let i2 = i + 2
                let lo = 5 * i + 65 * j
                let l1 = 5 * i1 + 65 * j
                let l2 = 5 * i2 + 65 * j
                let fac1 = 1.0 / sp_lhs[lo + 2]
                sp_lhs[lo + 3] = fac1 * sp_lhs[lo + 3]
                sp_lhs[lo + 4] = fac1 * sp_lhs[lo + 4]
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i1 + 65 * j + 845 * k
                let o2 = 5 * i2 + 65 * j + 845 * k
                let mutable m = 0
                while m < 3 {
                    sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                    m = m + 1
                }
                sp_lhs[l1 + 2] = sp_lhs[l1 + 2] - sp_lhs[l1 + 1] * sp_lhs[lo + 3]
                sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_lhs[l1 + 1] * sp_lhs[lo + 4]
                m = 0
                while m < 3 {
                    sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhs[l1 + 1] * sp_rhs[o + m]
                    m = m + 1
                }
                sp_lhs[l2 + 1] = sp_lhs[l2 + 1] - sp_lhs[l2] * sp_lhs[lo + 3]
                sp_lhs[l2 + 2] = sp_lhs[l2 + 2] - sp_lhs[l2] * sp_lhs[lo + 4]
                m = 0
                while m < 3 {
                    sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhs[l2] * sp_rhs[o + m]
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }

        // last two rows
        j = 1
        while j <= 10 {
            let i = 10
            let i1 = 11
            let lo = 5 * i + 65 * j
            let l1 = 5 * i1 + 65 * j
            let fac1 = 1.0 / sp_lhs[lo + 2]
            sp_lhs[lo + 3] = fac1 * sp_lhs[lo + 3]
            sp_lhs[lo + 4] = fac1 * sp_lhs[lo + 4]
            let o = 5 * i + 65 * j + 845 * k
            let o1 = 5 * i1 + 65 * j + 845 * k
            let mutable m = 0
            while m < 3 {
                sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                m = m + 1
            }
            sp_lhs[l1 + 2] = sp_lhs[l1 + 2] - sp_lhs[l1 + 1] * sp_lhs[lo + 3]
            sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_lhs[l1 + 1] * sp_lhs[lo + 4]
            m = 0
            while m < 3 {
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhs[l1 + 1] * sp_rhs[o + m]
                m = m + 1
            }
            let fac2 = 1.0 / sp_lhs[l1 + 2]
            m = 0
            while m < 3 {
                sp_rhs[o1 + m] = fac2 * sp_rhs[o1 + m]
                m = m + 1
            }
            j = j + 1
        }

        // u+c and u-c factors
        j = 1
        while j <= 10 {
            let mutable i = 0
            while i <= 9 {
                let i1 = i + 1
                let i2 = i + 2
                let lo = 5 * i + 65 * j
                let l1 = 5 * i1 + 65 * j
                let l2 = 5 * i2 + 65 * j
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i1 + 65 * j + 845 * k
                let o2 = 5 * i2 + 65 * j + 845 * k

                let mutable m = 3
                let fac1 = 1.0 / sp_lhsp[lo + 2]
                sp_lhsp[lo + 3] = fac1 * sp_lhsp[lo + 3]
                sp_lhsp[lo + 4] = fac1 * sp_lhsp[lo + 4]
                sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                sp_lhsp[l1 + 2] = sp_lhsp[l1 + 2] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 3]
                sp_lhsp[l1 + 3] = sp_lhsp[l1 + 3] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 4]
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsp[l1 + 1] * sp_rhs[o + m]
                sp_lhsp[l2 + 1] = sp_lhsp[l2 + 1] - sp_lhsp[l2] * sp_lhsp[lo + 3]
                sp_lhsp[l2 + 2] = sp_lhsp[l2 + 2] - sp_lhsp[l2] * sp_lhsp[lo + 4]
                sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhsp[l2] * sp_rhs[o + m]

                m = 4
                let fac1m = 1.0 / sp_lhsm[lo + 2]
                sp_lhsm[lo + 3] = fac1m * sp_lhsm[lo + 3]
                sp_lhsm[lo + 4] = fac1m * sp_lhsm[lo + 4]
                sp_rhs[o + m] = fac1m * sp_rhs[o + m]
                sp_lhsm[l1 + 2] = sp_lhsm[l1 + 2] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 3]
                sp_lhsm[l1 + 3] = sp_lhsm[l1 + 3] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 4]
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsm[l1 + 1] * sp_rhs[o + m]
                sp_lhsm[l2 + 1] = sp_lhsm[l2 + 1] - sp_lhsm[l2] * sp_lhsm[lo + 3]
                sp_lhsm[l2 + 2] = sp_lhsm[l2 + 2] - sp_lhsm[l2] * sp_lhsm[lo + 4]
                sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhsm[l2] * sp_rhs[o + m]
                i = i + 1
            }
            j = j + 1
        }

        // last two rows for u+c and u-c
        j = 1
        while j <= 10 {
            let i = 10
            let i1 = 11
            let lo = 5 * i + 65 * j
            let l1 = 5 * i1 + 65 * j
            let o = 5 * i + 65 * j + 845 * k
            let o1 = 5 * i1 + 65 * j + 845 * k

            let mutable m = 3
            let fac1 = 1.0 / sp_lhsp[lo + 2]
            sp_lhsp[lo + 3] = fac1 * sp_lhsp[lo + 3]
            sp_lhsp[lo + 4] = fac1 * sp_lhsp[lo + 4]
            sp_rhs[o + m] = fac1 * sp_rhs[o + m]
            sp_lhsp[l1 + 2] = sp_lhsp[l1 + 2] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 3]
            sp_lhsp[l1 + 3] = sp_lhsp[l1 + 3] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 4]
            sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsp[l1 + 1] * sp_rhs[o + m]

            m = 4
            let fac1m = 1.0 / sp_lhsm[lo + 2]
            sp_lhsm[lo + 3] = fac1m * sp_lhsm[lo + 3]
            sp_lhsm[lo + 4] = fac1m * sp_lhsm[lo + 4]
            sp_rhs[o + m] = fac1m * sp_rhs[o + m]
            sp_lhsm[l1 + 2] = sp_lhsm[l1 + 2] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 3]
            sp_lhsm[l1 + 3] = sp_lhsm[l1 + 3] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 4]
            sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsm[l1 + 1] * sp_rhs[o + m]

            sp_rhs[o1 + 3] = sp_rhs[o1 + 3] / sp_lhsp[l1 + 2]
            sp_rhs[o1 + 4] = sp_rhs[o1 + 4] / sp_lhsm[l1 + 2]
            j = j + 1
        }

        // backsubstitution
        j = 1
        while j <= 10 {
            let i = 10
            let i1 = 11
            let lo = 5 * i + 65 * j
            let o = 5 * i + 65 * j + 845 * k
            let o1 = 5 * i1 + 65 * j + 845 * k
            let mutable m = 0
            while m < 3 {
                sp_rhs[o + m] = sp_rhs[o + m] - sp_lhs[lo + 3] * sp_rhs[o1 + m]
                m = m + 1
            }
            sp_rhs[o + 3] = sp_rhs[o + 3] - sp_lhsp[lo + 3] * sp_rhs[o1 + 3]
            sp_rhs[o + 4] = sp_rhs[o + 4] - sp_lhsm[lo + 3] * sp_rhs[o1 + 4]
            j = j + 1
        }

        j = 1
        while j <= 10 {
            let mutable i = 9
            while i >= 0 {
                let i1 = i + 1
                let i2 = i + 2
                let lo = 5 * i + 65 * j
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i1 + 65 * j + 845 * k
                let o2 = 5 * i2 + 65 * j + 845 * k
                let mutable m = 0
                while m < 3 {
                    sp_rhs[o + m] = sp_rhs[o + m] - sp_lhs[lo + 3] * sp_rhs[o1 + m]
                        - sp_lhs[lo + 4] * sp_rhs[o2 + m]
                    m = m + 1
                }
                sp_rhs[o + 3] = sp_rhs[o + 3] - sp_lhsp[lo + 3] * sp_rhs[o1 + 3]
                    - sp_lhsp[lo + 4] * sp_rhs[o2 + 3]
                sp_rhs[o + 4] = sp_rhs[o + 4] - sp_lhsm[lo + 3] * sp_rhs[o1 + 4]
                    - sp_lhsm[lo + 4] * sp_rhs[o2 + 4]
                i = i - 1
            }
            j = j + 1
        }
        k = k + 1
    }
    sp_ninvr()
}

function sp_y_solve() -> unit {
    let mutable k = 1
    while k <= 10 {
        sp_lhsinitj(11, 10)

        // lhs for the u-eigenvalue
        let mutable i = 1
        while i <= 10 {
            let so = 13 * 0 + 169 * k
            let mutable j = 0
            while j <= 11 {
                let ru1 = sp_c3c4 * sp_rho_i[13 * j + 169 * k + i]
                sp_cv[j] = sp_vs[13 * j + 169 * k + i]
                sp_rhoq[j] = sp_max4(sp_dy3 + sp_con43 * ru1,
                    sp_dy5 + sp_c1c5 * ru1,
                    sp_dymax + ru1,
                    sp_dy1)
                j = j + 1
            }
            j = 1
            while j <= 10 {
                let lo = 5 * i + 65 * j
                sp_lhs[lo] = 0.0
                sp_lhs[lo + 1] = -sp_dtty2 * sp_cv[j - 1] - sp_dtty1 * sp_rhoq[j - 1]
                sp_lhs[lo + 2] = 1.0 + sp_c2dtty1 * sp_rhoq[j]
                sp_lhs[lo + 3] = sp_dtty2 * sp_cv[j + 1] - sp_dtty1 * sp_rhoq[j + 1]
                sp_lhs[lo + 4] = 0.0
                j = j + 1
            }
            i = i + 1
        }

        // fourth-order dissipation
        i = 1
        while i <= 10 {
            let l1 = 5 * i + 65
            sp_lhs[l1 + 2] = sp_lhs[l1 + 2] + sp_comz5
            sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_comz4
            sp_lhs[l1 + 4] = sp_lhs[l1 + 4] + sp_comz1
            let l2 = 5 * i + 130
            sp_lhs[l2 + 1] = sp_lhs[l2 + 1] - sp_comz4
            sp_lhs[l2 + 2] = sp_lhs[l2 + 2] + sp_comz6
            sp_lhs[l2 + 3] = sp_lhs[l2 + 3] - sp_comz4
            sp_lhs[l2 + 4] = sp_lhs[l2 + 4] + sp_comz1
            i = i + 1
        }
        let mutable j = 3
        while j <= 8 {
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                sp_lhs[lo] = sp_lhs[lo] + sp_comz1
                sp_lhs[lo + 1] = sp_lhs[lo + 1] - sp_comz4
                sp_lhs[lo + 2] = sp_lhs[lo + 2] + sp_comz6
                sp_lhs[lo + 3] = sp_lhs[lo + 3] - sp_comz4
                sp_lhs[lo + 4] = sp_lhs[lo + 4] + sp_comz1
                i = i + 1
            }
            j = j + 1
        }
        i = 1
        while i <= 10 {
            let l9 = 5 * i + 585
            sp_lhs[l9] = sp_lhs[l9] + sp_comz1
            sp_lhs[l9 + 1] = sp_lhs[l9 + 1] - sp_comz4
            sp_lhs[l9 + 2] = sp_lhs[l9 + 2] + sp_comz6
            sp_lhs[l9 + 3] = sp_lhs[l9 + 3] - sp_comz4
            let l10 = 5 * i + 650
            sp_lhs[l10] = sp_lhs[l10] + sp_comz1
            sp_lhs[l10 + 1] = sp_lhs[l10 + 1] - sp_comz4
            sp_lhs[l10 + 2] = sp_lhs[l10 + 2] + sp_comz5
            i = i + 1
        }

        // (u+c) and (u-c) factors
        j = 1
        while j <= 10 {
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                let so = 13 * j + 169 * k
                sp_lhsp[lo] = sp_lhs[lo]
                sp_lhsp[lo + 1] = sp_lhs[lo + 1] - sp_dtty2 * sp_speed[so - 13 + i]
                sp_lhsp[lo + 2] = sp_lhs[lo + 2]
                sp_lhsp[lo + 3] = sp_lhs[lo + 3] + sp_dtty2 * sp_speed[so + 13 + i]
                sp_lhsp[lo + 4] = sp_lhs[lo + 4]
                sp_lhsm[lo] = sp_lhs[lo]
                sp_lhsm[lo + 1] = sp_lhs[lo + 1] + sp_dtty2 * sp_speed[so - 13 + i]
                sp_lhsm[lo + 2] = sp_lhs[lo + 2]
                sp_lhsm[lo + 3] = sp_lhs[lo + 3] - sp_dtty2 * sp_speed[so + 13 + i]
                sp_lhsm[lo + 4] = sp_lhs[lo + 4]
                i = i + 1
            }
            j = j + 1
        }

        // forward elimination: first three factors
        j = 0
        while j <= 9 {
            let j1 = j + 1
            let j2 = j + 2
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                let l1 = 5 * i + 65 * j1
                let l2 = 5 * i + 65 * j2
                let fac1 = 1.0 / sp_lhs[lo + 2]
                sp_lhs[lo + 3] = fac1 * sp_lhs[lo + 3]
                sp_lhs[lo + 4] = fac1 * sp_lhs[lo + 4]
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i + 65 * j1 + 845 * k
                let o2 = 5 * i + 65 * j2 + 845 * k
                let mutable m = 0
                while m < 3 {
                    sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                    m = m + 1
                }
                sp_lhs[l1 + 2] = sp_lhs[l1 + 2] - sp_lhs[l1 + 1] * sp_lhs[lo + 3]
                sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_lhs[l1 + 1] * sp_lhs[lo + 4]
                m = 0
                while m < 3 {
                    sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhs[l1 + 1] * sp_rhs[o + m]
                    m = m + 1
                }
                sp_lhs[l2 + 1] = sp_lhs[l2 + 1] - sp_lhs[l2] * sp_lhs[lo + 3]
                sp_lhs[l2 + 2] = sp_lhs[l2 + 2] - sp_lhs[l2] * sp_lhs[lo + 4]
                m = 0
                while m < 3 {
                    sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhs[l2] * sp_rhs[o + m]
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }

        // last two rows
        let jj = 10
        let j1 = 11
        i = 1
        while i <= 10 {
            let lo = 5 * i + 65 * jj
            let l1 = 5 * i + 65 * j1
            let fac1 = 1.0 / sp_lhs[lo + 2]
            sp_lhs[lo + 3] = fac1 * sp_lhs[lo + 3]
            sp_lhs[lo + 4] = fac1 * sp_lhs[lo + 4]
            let o = 5 * i + 65 * jj + 845 * k
            let o1 = 5 * i + 65 * j1 + 845 * k
            let mutable m = 0
            while m < 3 {
                sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                m = m + 1
            }
            sp_lhs[l1 + 2] = sp_lhs[l1 + 2] - sp_lhs[l1 + 1] * sp_lhs[lo + 3]
            sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_lhs[l1 + 1] * sp_lhs[lo + 4]
            m = 0
            while m < 3 {
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhs[l1 + 1] * sp_rhs[o + m]
                m = m + 1
            }
            let fac2 = 1.0 / sp_lhs[l1 + 2]
            m = 0
            while m < 3 {
                sp_rhs[o1 + m] = fac2 * sp_rhs[o1 + m]
                m = m + 1
            }
            i = i + 1
        }

        // u+c and u-c factors
        j = 0
        while j <= 9 {
            let j1b = j + 1
            let j2b = j + 2
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                let l1 = 5 * i + 65 * j1b
                let l2 = 5 * i + 65 * j2b
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i + 65 * j1b + 845 * k
                let o2 = 5 * i + 65 * j2b + 845 * k

                let mutable m = 3
                let fac1 = 1.0 / sp_lhsp[lo + 2]
                sp_lhsp[lo + 3] = fac1 * sp_lhsp[lo + 3]
                sp_lhsp[lo + 4] = fac1 * sp_lhsp[lo + 4]
                sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                sp_lhsp[l1 + 2] = sp_lhsp[l1 + 2] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 3]
                sp_lhsp[l1 + 3] = sp_lhsp[l1 + 3] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 4]
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsp[l1 + 1] * sp_rhs[o + m]
                sp_lhsp[l2 + 1] = sp_lhsp[l2 + 1] - sp_lhsp[l2] * sp_lhsp[lo + 3]
                sp_lhsp[l2 + 2] = sp_lhsp[l2 + 2] - sp_lhsp[l2] * sp_lhsp[lo + 4]
                sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhsp[l2] * sp_rhs[o + m]

                m = 4
                let fac1m = 1.0 / sp_lhsm[lo + 2]
                sp_lhsm[lo + 3] = fac1m * sp_lhsm[lo + 3]
                sp_lhsm[lo + 4] = fac1m * sp_lhsm[lo + 4]
                sp_rhs[o + m] = fac1m * sp_rhs[o + m]
                sp_lhsm[l1 + 2] = sp_lhsm[l1 + 2] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 3]
                sp_lhsm[l1 + 3] = sp_lhsm[l1 + 3] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 4]
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsm[l1 + 1] * sp_rhs[o + m]
                sp_lhsm[l2 + 1] = sp_lhsm[l2 + 1] - sp_lhsm[l2] * sp_lhsm[lo + 3]
                sp_lhsm[l2 + 2] = sp_lhsm[l2 + 2] - sp_lhsm[l2] * sp_lhsm[lo + 4]
                sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhsm[l2] * sp_rhs[o + m]
                i = i + 1
            }
            j = j + 1
        }

        // last two rows for u+c and u-c
        let jy = 10
        let jy1 = 11
        i = 1
        while i <= 10 {
            let lo = 5 * i + 65 * jy
            let l1 = 5 * i + 65 * jy1
            let o = 5 * i + 65 * jy + 845 * k
            let o1 = 5 * i + 65 * jy1 + 845 * k

            let mutable m = 3
            let fac1 = 1.0 / sp_lhsp[lo + 2]
            sp_lhsp[lo + 3] = fac1 * sp_lhsp[lo + 3]
            sp_lhsp[lo + 4] = fac1 * sp_lhsp[lo + 4]
            sp_rhs[o + m] = fac1 * sp_rhs[o + m]
            sp_lhsp[l1 + 2] = sp_lhsp[l1 + 2] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 3]
            sp_lhsp[l1 + 3] = sp_lhsp[l1 + 3] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 4]
            sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsp[l1 + 1] * sp_rhs[o + m]

            m = 4
            let fac1m = 1.0 / sp_lhsm[lo + 2]
            sp_lhsm[lo + 3] = fac1m * sp_lhsm[lo + 3]
            sp_lhsm[lo + 4] = fac1m * sp_lhsm[lo + 4]
            sp_rhs[o + m] = fac1m * sp_rhs[o + m]
            sp_lhsm[l1 + 2] = sp_lhsm[l1 + 2] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 3]
            sp_lhsm[l1 + 3] = sp_lhsm[l1 + 3] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 4]
            sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsm[l1 + 1] * sp_rhs[o + m]

            sp_rhs[o1 + 3] = sp_rhs[o1 + 3] / sp_lhsp[l1 + 2]
            sp_rhs[o1 + 4] = sp_rhs[o1 + 4] / sp_lhsm[l1 + 2]
            i = i + 1
        }

        // backsubstitution
        i = 1
        while i <= 10 {
            let lo = 5 * i + 65 * jy
            let o = 5 * i + 65 * jy + 845 * k
            let o1 = 5 * i + 65 * jy1 + 845 * k
            let mutable m = 0
            while m < 3 {
                sp_rhs[o + m] = sp_rhs[o + m] - sp_lhs[lo + 3] * sp_rhs[o1 + m]
                m = m + 1
            }
            sp_rhs[o + 3] = sp_rhs[o + 3] - sp_lhsp[lo + 3] * sp_rhs[o1 + 3]
            sp_rhs[o + 4] = sp_rhs[o + 4] - sp_lhsm[lo + 3] * sp_rhs[o1 + 4]
            i = i + 1
        }

        j = 9
        while j >= 0 {
            let j1c = j + 1
            let j2c = j + 2
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * j
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i + 65 * j1c + 845 * k
                let o2 = 5 * i + 65 * j2c + 845 * k
                let mutable m = 0
                while m < 3 {
                    sp_rhs[o + m] = sp_rhs[o + m] - sp_lhs[lo + 3] * sp_rhs[o1 + m]
                        - sp_lhs[lo + 4] * sp_rhs[o2 + m]
                    m = m + 1
                }
                sp_rhs[o + 3] = sp_rhs[o + 3] - sp_lhsp[lo + 3] * sp_rhs[o1 + 3]
                    - sp_lhsp[lo + 4] * sp_rhs[o2 + 3]
                sp_rhs[o + 4] = sp_rhs[o + 4] - sp_lhsm[lo + 3] * sp_rhs[o1 + 4]
                    - sp_lhsm[lo + 4] * sp_rhs[o2 + 4]
                i = i + 1
            }
            j = j - 1
        }
        k = k + 1
    }
    sp_pinvr()
}

function sp_z_solve() -> unit {
    let mutable j = 1
    while j <= 10 {
        sp_lhsinitj(11, 10)

        // lhs for the u-eigenvalue
        let mutable i = 1
        while i <= 10 {
            let mutable k = 0
            while k <= 11 {
                let ru1 = sp_c3c4 * sp_rho_i[13 * j + 169 * k + i]
                sp_cv[k] = sp_ws[13 * j + 169 * k + i]
                sp_rhos[k] = sp_max4(sp_dz4 + sp_con43 * ru1,
                    sp_dz5 + sp_c1c5 * ru1,
                    sp_dzmax + ru1,
                    sp_dz1)
                k = k + 1
            }
            k = 1
            while k <= 10 {
                let lo = 5 * i + 65 * k
                sp_lhs[lo] = 0.0
                sp_lhs[lo + 1] = -sp_dttz2 * sp_cv[k - 1] - sp_dttz1 * sp_rhos[k - 1]
                sp_lhs[lo + 2] = 1.0 + sp_c2dttz1 * sp_rhos[k]
                sp_lhs[lo + 3] = sp_dttz2 * sp_cv[k + 1] - sp_dttz1 * sp_rhos[k + 1]
                sp_lhs[lo + 4] = 0.0
                k = k + 1
            }
            i = i + 1
        }

        // fourth-order dissipation
        i = 1
        while i <= 10 {
            let l1 = 5 * i + 65
            sp_lhs[l1 + 2] = sp_lhs[l1 + 2] + sp_comz5
            sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_comz4
            sp_lhs[l1 + 4] = sp_lhs[l1 + 4] + sp_comz1
            let l2 = 5 * i + 130
            sp_lhs[l2 + 1] = sp_lhs[l2 + 1] - sp_comz4
            sp_lhs[l2 + 2] = sp_lhs[l2 + 2] + sp_comz6
            sp_lhs[l2 + 3] = sp_lhs[l2 + 3] - sp_comz4
            sp_lhs[l2 + 4] = sp_lhs[l2 + 4] + sp_comz1
            i = i + 1
        }
        let mutable k = 3
        while k <= 8 {
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * k
                sp_lhs[lo] = sp_lhs[lo] + sp_comz1
                sp_lhs[lo + 1] = sp_lhs[lo + 1] - sp_comz4
                sp_lhs[lo + 2] = sp_lhs[lo + 2] + sp_comz6
                sp_lhs[lo + 3] = sp_lhs[lo + 3] - sp_comz4
                sp_lhs[lo + 4] = sp_lhs[lo + 4] + sp_comz1
                i = i + 1
            }
            k = k + 1
        }
        i = 1
        while i <= 10 {
            let l9 = 5 * i + 585
            sp_lhs[l9] = sp_lhs[l9] + sp_comz1
            sp_lhs[l9 + 1] = sp_lhs[l9 + 1] - sp_comz4
            sp_lhs[l9 + 2] = sp_lhs[l9 + 2] + sp_comz6
            sp_lhs[l9 + 3] = sp_lhs[l9 + 3] - sp_comz4
            let l10 = 5 * i + 650
            sp_lhs[l10] = sp_lhs[l10] + sp_comz1
            sp_lhs[l10 + 1] = sp_lhs[l10 + 1] - sp_comz4
            sp_lhs[l10 + 2] = sp_lhs[l10 + 2] + sp_comz5
            i = i + 1
        }

        // (u+c) and (u-c) factors
        k = 1
        while k <= 10 {
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * k
                let so = 13 * j + 169 * k
                sp_lhsp[lo] = sp_lhs[lo]
                sp_lhsp[lo + 1] = sp_lhs[lo + 1] - sp_dttz2 * sp_speed[so - 169 + i]
                sp_lhsp[lo + 2] = sp_lhs[lo + 2]
                sp_lhsp[lo + 3] = sp_lhs[lo + 3] + sp_dttz2 * sp_speed[so + 169 + i]
                sp_lhsp[lo + 4] = sp_lhs[lo + 4]
                sp_lhsm[lo] = sp_lhs[lo]
                sp_lhsm[lo + 1] = sp_lhs[lo + 1] + sp_dttz2 * sp_speed[so - 169 + i]
                sp_lhsm[lo + 2] = sp_lhs[lo + 2]
                sp_lhsm[lo + 3] = sp_lhs[lo + 3] - sp_dttz2 * sp_speed[so + 169 + i]
                sp_lhsm[lo + 4] = sp_lhs[lo + 4]
                i = i + 1
            }
            k = k + 1
        }

        // forward elimination: first three factors
        k = 0
        while k <= 9 {
            let k1 = k + 1
            let k2 = k + 2
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * k
                let l1 = 5 * i + 65 * k1
                let l2 = 5 * i + 65 * k2
                let fac1 = 1.0 / sp_lhs[lo + 2]
                sp_lhs[lo + 3] = fac1 * sp_lhs[lo + 3]
                sp_lhs[lo + 4] = fac1 * sp_lhs[lo + 4]
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i + 65 * j + 845 * k1
                let o2 = 5 * i + 65 * j + 845 * k2
                let mutable m = 0
                while m < 3 {
                    sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                    m = m + 1
                }
                sp_lhs[l1 + 2] = sp_lhs[l1 + 2] - sp_lhs[l1 + 1] * sp_lhs[lo + 3]
                sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_lhs[l1 + 1] * sp_lhs[lo + 4]
                m = 0
                while m < 3 {
                    sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhs[l1 + 1] * sp_rhs[o + m]
                    m = m + 1
                }
                sp_lhs[l2 + 1] = sp_lhs[l2 + 1] - sp_lhs[l2] * sp_lhs[lo + 3]
                sp_lhs[l2 + 2] = sp_lhs[l2 + 2] - sp_lhs[l2] * sp_lhs[lo + 4]
                m = 0
                while m < 3 {
                    sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhs[l2] * sp_rhs[o + m]
                    m = m + 1
                }
                i = i + 1
            }
            k = k + 1
        }

        // last two rows
        let kk = 10
        let k1v = 11
        i = 1
        while i <= 10 {
            let lo = 5 * i + 65 * kk
            let l1 = 5 * i + 65 * k1v
            let fac1 = 1.0 / sp_lhs[lo + 2]
            sp_lhs[lo + 3] = fac1 * sp_lhs[lo + 3]
            sp_lhs[lo + 4] = fac1 * sp_lhs[lo + 4]
            let o = 5 * i + 65 * j + 845 * kk
            let o1 = 5 * i + 65 * j + 845 * k1v
            let mutable m = 0
            while m < 3 {
                sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                m = m + 1
            }
            sp_lhs[l1 + 2] = sp_lhs[l1 + 2] - sp_lhs[l1 + 1] * sp_lhs[lo + 3]
            sp_lhs[l1 + 3] = sp_lhs[l1 + 3] - sp_lhs[l1 + 1] * sp_lhs[lo + 4]
            m = 0
            while m < 3 {
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhs[l1 + 1] * sp_rhs[o + m]
                m = m + 1
            }
            let fac2 = 1.0 / sp_lhs[l1 + 2]
            m = 0
            while m < 3 {
                sp_rhs[o1 + m] = fac2 * sp_rhs[o1 + m]
                m = m + 1
            }
            i = i + 1
        }

        // u+c and u-c factors
        k = 0
        while k <= 9 {
            let k1 = k + 1
            let k2 = k + 2
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * k
                let l1 = 5 * i + 65 * k1
                let l2 = 5 * i + 65 * k2
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i + 65 * j + 845 * k1
                let o2 = 5 * i + 65 * j + 845 * k2

                let mutable m = 3
                let fac1 = 1.0 / sp_lhsp[lo + 2]
                sp_lhsp[lo + 3] = fac1 * sp_lhsp[lo + 3]
                sp_lhsp[lo + 4] = fac1 * sp_lhsp[lo + 4]
                sp_rhs[o + m] = fac1 * sp_rhs[o + m]
                sp_lhsp[l1 + 2] = sp_lhsp[l1 + 2] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 3]
                sp_lhsp[l1 + 3] = sp_lhsp[l1 + 3] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 4]
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsp[l1 + 1] * sp_rhs[o + m]
                sp_lhsp[l2 + 1] = sp_lhsp[l2 + 1] - sp_lhsp[l2] * sp_lhsp[lo + 3]
                sp_lhsp[l2 + 2] = sp_lhsp[l2 + 2] - sp_lhsp[l2] * sp_lhsp[lo + 4]
                sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhsp[l2] * sp_rhs[o + m]

                m = 4
                let fac1m = 1.0 / sp_lhsm[lo + 2]
                sp_lhsm[lo + 3] = fac1m * sp_lhsm[lo + 3]
                sp_lhsm[lo + 4] = fac1m * sp_lhsm[lo + 4]
                sp_rhs[o + m] = fac1m * sp_rhs[o + m]
                sp_lhsm[l1 + 2] = sp_lhsm[l1 + 2] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 3]
                sp_lhsm[l1 + 3] = sp_lhsm[l1 + 3] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 4]
                sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsm[l1 + 1] * sp_rhs[o + m]
                sp_lhsm[l2 + 1] = sp_lhsm[l2 + 1] - sp_lhsm[l2] * sp_lhsm[lo + 3]
                sp_lhsm[l2 + 2] = sp_lhsm[l2 + 2] - sp_lhsm[l2] * sp_lhsm[lo + 4]
                sp_rhs[o2 + m] = sp_rhs[o2 + m] - sp_lhsm[l2] * sp_rhs[o + m]
                i = i + 1
            }
            k = k + 1
        }

        // last two rows for u+c and u-c
        let kz = 10
        let kz1 = 11
        i = 1
        while i <= 10 {
            let lo = 5 * i + 65 * kz
            let l1 = 5 * i + 65 * kz1
            let o = 5 * i + 65 * j + 845 * kz
            let o1 = 5 * i + 65 * j + 845 * kz1

            let mutable m = 3
            let fac1 = 1.0 / sp_lhsp[lo + 2]
            sp_lhsp[lo + 3] = fac1 * sp_lhsp[lo + 3]
            sp_lhsp[lo + 4] = fac1 * sp_lhsp[lo + 4]
            sp_rhs[o + m] = fac1 * sp_rhs[o + m]
            sp_lhsp[l1 + 2] = sp_lhsp[l1 + 2] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 3]
            sp_lhsp[l1 + 3] = sp_lhsp[l1 + 3] - sp_lhsp[l1 + 1] * sp_lhsp[lo + 4]
            sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsp[l1 + 1] * sp_rhs[o + m]

            m = 4
            let fac1m = 1.0 / sp_lhsm[lo + 2]
            sp_lhsm[lo + 3] = fac1m * sp_lhsm[lo + 3]
            sp_lhsm[lo + 4] = fac1m * sp_lhsm[lo + 4]
            sp_rhs[o + m] = fac1m * sp_rhs[o + m]
            sp_lhsm[l1 + 2] = sp_lhsm[l1 + 2] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 3]
            sp_lhsm[l1 + 3] = sp_lhsm[l1 + 3] - sp_lhsm[l1 + 1] * sp_lhsm[lo + 4]
            sp_rhs[o1 + m] = sp_rhs[o1 + m] - sp_lhsm[l1 + 1] * sp_rhs[o + m]

            sp_rhs[o1 + 3] = sp_rhs[o1 + 3] / sp_lhsp[l1 + 2]
            sp_rhs[o1 + 4] = sp_rhs[o1 + 4] / sp_lhsm[l1 + 2]
            i = i + 1
        }

        // backsubstitution
        i = 1
        while i <= 10 {
            let lo = 5 * i + 65 * kz
            let o = 5 * i + 65 * j + 845 * kz
            let o1 = 5 * i + 65 * j + 845 * kz1
            let mutable m = 0
            while m < 3 {
                sp_rhs[o + m] = sp_rhs[o + m] - sp_lhs[lo + 3] * sp_rhs[o1 + m]
                m = m + 1
            }
            sp_rhs[o + 3] = sp_rhs[o + 3] - sp_lhsp[lo + 3] * sp_rhs[o1 + 3]
            sp_rhs[o + 4] = sp_rhs[o + 4] - sp_lhsm[lo + 3] * sp_rhs[o1 + 4]
            i = i + 1
        }

        k = 9
        while k >= 0 {
            let k1c = k + 1
            let k2c = k + 2
            i = 1
            while i <= 10 {
                let lo = 5 * i + 65 * k
                let o = 5 * i + 65 * j + 845 * k
                let o1 = 5 * i + 65 * j + 845 * k1c
                let o2 = 5 * i + 65 * j + 845 * k2c
                let mutable m = 0
                while m < 3 {
                    sp_rhs[o + m] = sp_rhs[o + m] - sp_lhs[lo + 3] * sp_rhs[o1 + m]
                        - sp_lhs[lo + 4] * sp_rhs[o2 + m]
                    m = m + 1
                }
                sp_rhs[o + 3] = sp_rhs[o + 3] - sp_lhsp[lo + 3] * sp_rhs[o1 + 3]
                    - sp_lhsp[lo + 4] * sp_rhs[o2 + 3]
                sp_rhs[o + 4] = sp_rhs[o + 4] - sp_lhsm[lo + 3] * sp_rhs[o1 + 4]
                    - sp_lhsm[lo + 4] * sp_rhs[o2 + 4]
                i = i + 1
            }
            k = k - 1
        }
        j = j + 1
    }
    sp_tzetar()
}

function sp_add() -> unit {
    let mutable k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                let mutable m = 0
                while m < 5 {
                    sp_u[o + m] = sp_u[o + m] + sp_rhs[o + m]
                    m = m + 1
                }
                i = i + 1
            }
            j = j + 1
        }
        k = k + 1
    }
}

function sp_adi() -> unit {
    sp_compute_rhs()
    sp_txinvr()
    sp_x_solve()
    sp_y_solve()
    sp_z_solve()
    sp_add()
}

function sp_error_norm() -> unit {
    let mutable m = 1
    while m <= 5 {
        sp_xce[m - 1] = 0.0
        m = m + 1
    }
    let mutable k = 0
    while k <= 11 {
        let zeta = (k as Float) * sp_dnzm1
        let mutable j = 0
        while j <= 11 {
            let eta = (j as Float) * sp_dnym1
            let mutable i = 0
            while i <= 11 {
                let xi = (i as Float) * sp_dnxm1
                sp_exact_solution(xi, eta, zeta)
                let o = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let add = sp_u[o + m - 1] - sp_dtmp[m - 1]
                    sp_xce[m - 1] = sp_xce[m - 1] + add * add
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
        sp_xce[m - 1] = sp_xce[m - 1] / 10.0
        sp_xce[m - 1] = sp_xce[m - 1] / 10.0
        sp_xce[m - 1] = sp_xce[m - 1] / 10.0
        sp_xce[m - 1] = sqrt(sp_xce[m - 1])
        m = m + 1
    }
}

function sp_rhs_norm() -> unit {
    let mutable m = 1
    while m <= 5 {
        sp_xcr[m - 1] = 0.0
        m = m + 1
    }
    let mutable k = 1
    while k <= 10 {
        let mutable j = 1
        while j <= 10 {
            let mutable i = 1
            while i <= 10 {
                let o = 5 * i + 65 * j + 845 * k
                m = 1
                while m <= 5 {
                    let add = sp_rhs[o + m - 1]
                    sp_xcr[m - 1] = sp_xcr[m - 1] + add * add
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
        sp_xcr[m - 1] = sp_xcr[m - 1] / 10.0
        sp_xcr[m - 1] = sp_xcr[m - 1] / 10.0
        sp_xcr[m - 1] = sp_xcr[m - 1] / 10.0
        sp_xcr[m - 1] = sqrt(sp_xcr[m - 1])
        m = m + 1
    }
}

function sp_verify() -> unit {
    sp_error_norm()
    sp_compute_rhs()
    sp_rhs_norm()
    let mutable m = 1
    while m <= 5 {
        sp_xcr[m - 1] = sp_xcr[m - 1] / sp_dt
        m = m + 1
    }

    // class S reference values, 12x12x12 after 100 time steps, dt = 0.015
    sp_xcrref[0] = 2.7470315451339479e-02
    sp_xcrref[1] = 1.0360746705285417e-02
    sp_xcrref[2] = 1.6235745065095532e-02
    sp_xcrref[3] = 1.5840557224455615e-02
    sp_xcrref[4] = 3.4849040609362460e-02
    sp_xceref[0] = 2.7289258557377227e-05
    sp_xceref[1] = 1.0364446640837285e-05
    sp_xceref[2] = 1.6154798287166471e-05
    sp_xceref[3] = 1.5750704994480102e-05
    sp_xceref[4] = 3.4177666183390531e-05

    let mutable verified = 1
    if fabs(sp_dt - 0.015) > 1.0e-8 { verified = 0 }
    m = 1
    while m <= 5 {
        let d1 = fabs((sp_xcr[m - 1] - sp_xcrref[m - 1]) / sp_xcrref[m - 1])
        let d2 = fabs((sp_xce[m - 1] - sp_xceref[m - 1]) / sp_xceref[m - 1])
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
            format_float(sp_xcr[m - 1], 17))
        m = m + 1
    }
    println(" Comparison of RMS-norms of solution error")
    m = 1
    while m <= 5 {
        println(" RMS error " + to_string(m) + " " +
            format_float(sp_xce[m - 1], 17))
        m = m + 1
    }
    if verified == 1 {
        println(" Verification = SUCCESSFUL")
    } else {
        println(" Verification = UNSUCCESSFUL")
    }
}

function main() -> integer {
    sp_dt = 0.015
    sp_set_constants()

    sp_exact_rhs()
    sp_initialize()

    // do one time step to touch all code, and reinitialize
    sp_adi()
    sp_initialize()

    println(" NAS Parallel Benchmarks (NPB3.3-SER) - SP Benchmark")
    println(" Size:   12x  12x  12")
    println(" Iterations:  100    dt:   0.015000")

    let mutable step = 1
    while step <= 100 {
        if step == 1 || step % 20 == 0 {
            println(" Time step " + to_string(step))
        }
        sp_adi()
        step = step + 1
    }
    sp_verify()
    return 0
}
